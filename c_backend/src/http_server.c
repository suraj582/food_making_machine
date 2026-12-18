#include "app.h"
#include <ctype.h>
#include <openssl/crypto.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_BODY 65536

static enum MHD_Result respond_json(struct MHD_Connection *connection, unsigned int status, json_t *object) {
    char *encoded = json_dumps(object, JSON_COMPACT | JSON_ENSURE_ASCII);
    json_decref(object);
    if (!encoded) return MHD_NO;
    struct MHD_Response *response = MHD_create_response_from_buffer(strlen(encoded), encoded, MHD_RESPMEM_MUST_FREE);
    if (!response) { free(encoded); return MHD_NO; }
    MHD_add_response_header(response, MHD_HTTP_HEADER_CONTENT_TYPE, "application/json; charset=utf-8");
    MHD_add_response_header(response, MHD_HTTP_HEADER_CACHE_CONTROL, "no-store");
    MHD_add_response_header(response, "X-Content-Type-Options", "nosniff");
    enum MHD_Result queued = MHD_queue_response(connection, status, response);
    MHD_destroy_response(response);
    return queued;
}

static enum MHD_Result error_json(struct MHD_Connection *connection, unsigned int status, const char *code, const char *message) {
    json_t *body = json_object();
    json_object_set_new(body, "error", json_string(message));
    json_object_set_new(body, "code", json_string(code));
    return respond_json(connection, status, body);
}

static char *bearer_token(struct MHD_Connection *connection) {
    const char *header = MHD_lookup_connection_value(connection, MHD_HEADER_KIND, MHD_HTTP_HEADER_AUTHORIZATION);
    if (!header || strncmp(header, "Bearer ", 7) || strlen(header + 7) > 128) return NULL;
    return strdup(header + 7);
}

static auth_access_result authorize_request(struct MHD_Connection *connection, const char *permission,
                                            char **user_id, char **username, char **role) {
    char *token = bearer_token(connection);
    if (!token) return AUTH_ACCESS_UNAUTHENTICATED;
    auth_access_result result = auth_authorize(token, permission, user_id, username, role);
    memset(token, 0, strlen(token));
    free(token);
    return result;
}

static enum MHD_Result authorization_error(struct MHD_Connection *connection,
                                           auth_access_result access,
                                           const char *forbidden_message) {
    if (access == AUTH_ACCESS_UNAUTHENTICATED)
        return error_json(connection, MHD_HTTP_UNAUTHORIZED, "unauthorized", "Sign in to continue.");
    if (access == AUTH_ACCESS_UNAVAILABLE)
        return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "authorization_unavailable", "Access could not be verified. Try again later.");
    return error_json(connection, MHD_HTTP_FORBIDDEN, "forbidden", forbidden_message);
}

static json_t *result_array(PGresult *result, int columns, const char *const *keys) {
    json_t *items = json_array();
    if (!result || PQresultStatus(result) != PGRES_TUPLES_OK) return items;
    for (int row = 0; row < PQntuples(result); row++) {
        json_t *item = json_object();
        for (int column = 0; column < columns; column++) {
            const char *value = PQgetisnull(result, row, column) ? NULL : PQgetvalue(result, row, column);
            json_object_set_new(item, keys[column], value ? json_string(value) : json_null());
        }
        json_array_append_new(items, item);
    }
    return items;
}

static int utf8_character_count(const unsigned char *text, size_t length, size_t *count) {
    size_t i = 0;
    size_t characters = 0;
    while (i < length) {
        unsigned char first = text[i];
        if (first <= 0x7f) {
            i++;
        } else if (first >= 0xc2 && first <= 0xdf) {
            if (i + 1 >= length || (text[i + 1] & 0xc0) != 0x80) return 0;
            i += 2;
        } else if (first >= 0xe0 && first <= 0xef) {
            if (i + 2 >= length || (text[i + 1] & 0xc0) != 0x80 ||
                (text[i + 2] & 0xc0) != 0x80 ||
                (first == 0xe0 && text[i + 1] < 0xa0) ||
                (first == 0xed && text[i + 1] >= 0xa0)) return 0;
            i += 3;
        } else if (first >= 0xf0 && first <= 0xf4) {
            if (i + 3 >= length || (text[i + 1] & 0xc0) != 0x80 ||
                (text[i + 2] & 0xc0) != 0x80 || (text[i + 3] & 0xc0) != 0x80 ||
                (first == 0xf0 && text[i + 1] < 0x90) ||
                (first == 0xf4 && text[i + 1] >= 0x90)) return 0;
            i += 4;
        } else {
            return 0;
        }
        characters++;
    }
    *count = characters;
    return 1;
}

static void audit(const char *user_id, const char *action, const char *outcome) {
    const char *values[] = {user_id, action, outcome};
    PGresult *result = db_exec_params("INSERT INTO audit_logs(user_id,action,outcome) VALUES($1,$2,$3)", 3, values);
    if (result) PQclear(result);
}

static void cleanse_json_string(json_t *object, const char *key) {
    const char *value = json_string_value(json_object_get(object, key));
    if (value) OPENSSL_cleanse((void *)value, strlen(value));
}

static enum MHD_Result route(struct MHD_Connection *connection, const char *url,
                             const char *method, const char *body) {
    if (!strcmp(method, MHD_HTTP_METHOD_GET) && !strcmp(url, "/api/v1/health")) {
        json_t *health = json_object();
        json_object_set_new(health, "backend", json_string("ok"));
        json_object_set_new(health, "database", json_string(db_health() ? "connected" : "unavailable"));
        json_object_set_new(health, "mqtt", json_string(mqtt_status()));
        json_object_set_new(health, "machine", json_string("unknown"));
        json_object_set_new(health, "control_enabled", json_false());
        json_object_set_new(health, "machine_protocol", json_string("pending_vendor_specification"));
        return respond_json(connection, MHD_HTTP_OK, health);
    }

    if (!strcmp(method, MHD_HTTP_METHOD_POST) && !strcmp(url, "/api/v1/auth/login")) {
        json_error_t parse_error;
        json_t *request = json_loads(body ? body : "", JSON_REJECT_DUPLICATES, &parse_error);
        if (!json_is_object(request)) {
            if (request) json_decref(request);
            return error_json(connection, MHD_HTTP_BAD_REQUEST, "invalid_json", "Request body must be a JSON object.");
        }
        const char *username = json_string_value(json_object_get(request, "username"));
        const char *password = json_string_value(json_object_get(request, "password"));
        char *token = NULL;
        json_t *user = NULL;
        auth_login_result login_result = username && password
            ? auth_login(username, password, &token, &user)
            : AUTH_LOGIN_INVALID;
        cleanse_json_string(request, "password");
        json_decref(request);
        if (login_result == AUTH_LOGIN_UNAVAILABLE)
            return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "authentication_unavailable", "Sign-in is temporarily unavailable. Try again later.");
        if (login_result != AUTH_LOGIN_SUCCESS)
            return error_json(connection, MHD_HTTP_UNAUTHORIZED, "invalid_credentials", "Username or password is incorrect, or access is temporarily locked.");
        json_t *response = json_object();
        json_object_set_new(response, "token", json_string(token));
        json_object_set_new(response, "user", user);
        memset(token, 0, strlen(token));
        free(token);
        return respond_json(connection, MHD_HTTP_OK, response);
    }

    if (!strcmp(method, MHD_HTTP_METHOD_POST) && !strcmp(url, "/api/v1/auth/logout")) {
        char *token = bearer_token(connection);
        if (token) {
            char *user_id = NULL, *username = NULL, *role = NULL;
            if (auth_lookup_identity(token, &user_id, &username, &role)) {
                audit(user_id, "user_logout", "success");
            }
            free(user_id); free(username); free(role);
            auth_logout(token);
            memset(token, 0, strlen(token)); free(token);
        }
        return respond_json(connection, MHD_HTTP_OK, json_object());
    }

    if (!strcmp(method, MHD_HTTP_METHOD_POST) && !strcmp(url, "/api/v1/auth/change-password")) {
        char *token = bearer_token(connection);
        if (!token) return error_json(connection, MHD_HTTP_UNAUTHORIZED, "unauthorized", "Sign in to change your password.");
        json_error_t parse_error;
        json_t *request = json_loads(body ? body : "", JSON_REJECT_DUPLICATES, &parse_error);
        if (!json_is_object(request)) {
            if (request) json_decref(request);
            memset(token, 0, strlen(token)); free(token);
            return error_json(connection, MHD_HTTP_BAD_REQUEST, "invalid_json", "Request body must be a JSON object.");
        }
        const char *current = json_string_value(json_object_get(request, "current_password"));
        const char *replacement = json_string_value(json_object_get(request, "new_password"));
        auth_change_result changed = auth_change_password(token, current, replacement);
        cleanse_json_string(request, "current_password");
        cleanse_json_string(request, "new_password");
        json_decref(request);
        memset(token, 0, strlen(token)); free(token);
        if (changed == AUTH_CHANGE_UNAUTHORIZED) return error_json(connection, MHD_HTTP_UNAUTHORIZED, "unauthorized", "Your session has expired. Sign in again to change your password.");
        if (changed == AUTH_CHANGE_INVALID) return error_json(connection, MHD_HTTP_BAD_REQUEST, "password_change_invalid", "Check your current password. New passwords must be at least 12 characters.");
        if (changed == AUTH_CHANGE_CONFLICT) return error_json(connection, MHD_HTTP_CONFLICT, "password_change_conflict", "The password changed during this request. Sign in again and retry.");
        if (changed == AUTH_CHANGE_UNAVAILABLE) return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "authentication_unavailable", "Password change is temporarily unavailable. Try again later.");
        return respond_json(connection, MHD_HTTP_OK, json_object());
    }

    if (!strcmp(method, MHD_HTTP_METHOD_GET) && !strcmp(url, "/api/v1/auth/me")) {
        char *user_id = NULL, *username = NULL, *role = NULL;
        char *token = bearer_token(connection);
        if (!token || !auth_lookup_identity(token, &user_id, &username, &role)) {
            if (token) { memset(token, 0, strlen(token)); free(token); }
            free(user_id); free(username); free(role);
            return error_json(connection, MHD_HTTP_UNAUTHORIZED, "unauthorized", "Sign in to continue.");
        }
        memset(token, 0, strlen(token)); free(token);
        json_t *user = json_object();
        json_object_set_new(user, "id", json_string(user_id));
        json_object_set_new(user, "username", json_string(username));
        json_object_set_new(user, "role", json_string(role));
        json_t *response = json_object();
        json_object_set_new(response, "user", user);
        free(user_id); free(username); free(role);
        return respond_json(connection, MHD_HTTP_OK, response);
    }

    if (!strcmp(method, MHD_HTTP_METHOD_GET) && !strcmp(url, "/api/v1/machines")) {
        char *user_id = NULL, *username = NULL, *role = NULL;
        auth_access_result access = authorize_request(connection, "machines:read", &user_id, &username, &role);
        if (access != AUTH_ACCESS_ALLOWED) { free(user_id); free(username); free(role); return authorization_error(connection, access, "You do not have permission to view machines."); }
        free(user_id); free(username); free(role);
        PGresult *result = db_exec_params("SELECT machine_key,name,serial_number,'unknown' FROM machines WHERE enabled=true ORDER BY name", 0, NULL);
        if (!result || PQresultStatus(result) != PGRES_TUPLES_OK) { if (result) PQclear(result); return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "database_unavailable", "Machine records are temporarily unavailable."); }
        const char *keys[] = {"machine_id","name","serial_number","status"};
        json_t *response = json_object();
        json_object_set_new(response, "items", result_array(result, 4, keys));
        PQclear(result);
        return respond_json(connection, MHD_HTTP_OK, response);
    }

    if (!strcmp(method, MHD_HTTP_METHOD_GET) && !strcmp(url, "/api/v1/foods")) {
        char *user_id = NULL, *username = NULL, *role = NULL;
        auth_access_result access = authorize_request(connection, "foods:read", &user_id, &username, &role);
        if (access != AUTH_ACCESS_ALLOWED) { free(user_id); free(username); free(role); return authorization_error(connection, access, "You do not have permission to view food items."); }
        free(user_id); free(username); free(role);
        PGresult *result = db_exec_params(
            "SELECT f.food_key,f.name,f.description,f.category,f.image_url,"
            "CASE WHEN f.available AND EXISTS(SELECT 1 FROM recipes r WHERE r.food_id=f.id AND r.approved) THEN 'true' ELSE 'false' END,"
            "COALESCE((SELECT json_agg(json_build_object('recipe_id',r.recipe_key,'machine_id',m.machine_key,"
            "'estimated_preparation_seconds',r.estimated_preparation_seconds) ORDER BY r.recipe_key)::text "
            "FROM recipes r LEFT JOIN machines m ON m.id=r.machine_id WHERE r.food_id=f.id AND r.approved),'[]') "
            "FROM foods f ORDER BY f.category,f.name", 0, NULL);
        if (!result || PQresultStatus(result) != PGRES_TUPLES_OK) { if (result) PQclear(result); return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "database_unavailable", "Food catalogue is temporarily unavailable."); }
        json_t *items = json_array();
        for (int i = 0; i < PQntuples(result); i++) {
            json_t *item = json_object();
            json_object_set_new(item, "id", json_string(PQgetvalue(result, i, 0)));
            json_object_set_new(item, "name", json_string(PQgetvalue(result, i, 1)));
            json_object_set_new(item, "description", json_string(PQgetvalue(result, i, 2)));
            json_object_set_new(item, "category", json_string(PQgetvalue(result, i, 3)));
            json_object_set_new(item, "image_url", PQgetisnull(result, i, 4) ? json_null() : json_string(PQgetvalue(result, i, 4)));
            json_object_set_new(item, "available", json_boolean(!strcmp(PQgetvalue(result, i, 5), "true")));
            json_error_t parse_error;
            json_t *recipes = json_loads(PQgetvalue(result, i, 6), 0, &parse_error);
            if (!json_is_array(recipes)) {
                if (recipes) json_decref(recipes);
                recipes = json_array();
            }
            json_object_set_new(item, "recipes", recipes);
            json_array_append_new(items, item);
        }
        PQclear(result);
        json_t *response = json_object();
        json_object_set_new(response, "items", items);
        return respond_json(connection, MHD_HTTP_OK, response);
    }

    if (!strcmp(method, MHD_HTTP_METHOD_GET) && !strcmp(url, "/api/v1/preparations")) {
        char *user_id = NULL, *username = NULL, *role = NULL;
        auth_access_result access = authorize_request(connection, "preparations:read", &user_id, &username, &role);
        if (access != AUTH_ACCESS_ALLOWED) { free(user_id); free(username); free(role); return authorization_error(connection, access, "You do not have permission to view preparation history."); }
        free(user_id); free(username); free(role);
        const char *limit_text = MHD_lookup_connection_value(connection, MHD_GET_ARGUMENT_KIND, "limit");
        const char *offset_text = MHD_lookup_connection_value(connection, MHD_GET_ARGUMENT_KIND, "offset");
        const char *search_text = MHD_lookup_connection_value(connection, MHD_GET_ARGUMENT_KIND, "q");
        const char *status_text = MHD_lookup_connection_value(connection, MHD_GET_ARGUMENT_KIND, "status");
        long limit = limit_text ? strtol(limit_text, NULL, 10) : 50;
        long offset = offset_text ? strtol(offset_text, NULL, 10) : 0;
        if (limit < 1 || limit > 100) limit = 50;
        if (offset < 0 || offset > 10000000) offset = 0;
        char search_value[513] = "";
        if (search_text) {
            size_t bytes = strlen(search_text);
            size_t characters = 0;
            if (bytes > 512 || !utf8_character_count((const unsigned char *)search_text, bytes, &characters))
                return error_json(connection, MHD_HTTP_BAD_REQUEST, "invalid_search", "History search must contain valid UTF-8 text.");
            if (characters > 128)
                return error_json(connection, MHD_HTTP_BAD_REQUEST, "search_too_long", "History search must be 128 characters or fewer.");
            snprintf(search_value, sizeof(search_value), "%s", search_text);
        }
        static const char *const statuses[] = {"pending","acknowledged","preparing","completed","cancelled","rejected","timed_out","failed","unknown"};
        if (status_text && *status_text) {
            int valid_status = 0;
            for (size_t i = 0; i < sizeof(statuses) / sizeof(statuses[0]); i++) {
                if (!strcmp(status_text, statuses[i])) { valid_status = 1; break; }
            }
            if (!valid_status) return error_json(connection, MHD_HTTP_BAD_REQUEST, "invalid_status_filter", "The requested preparation status filter is not supported.");
        }
        char limit_value[16], offset_value[16];
        snprintf(limit_value, sizeof(limit_value), "%ld", limit);
        snprintf(offset_value, sizeof(offset_value), "%ld", offset);
        const char *status_value = status_text ? status_text : "";
        const char *values[] = {limit_value, offset_value, search_value, status_value};
        PGresult *result = db_exec_params(
            "SELECT p.id::text,COALESCE(f.name,''),p.started_at::text,p.completed_at::text,"
            "CASE WHEN p.completed_at IS NOT NULL AND p.started_at IS NOT NULL "
            "THEN GREATEST(0,FLOOR(EXTRACT(EPOCH FROM (p.completed_at-p.started_at))))::bigint::text "
            "ELSE NULL END,p.status,m.machine_key "
            "FROM preparation_sessions p JOIN machines m ON m.id=p.machine_id LEFT JOIN foods f ON f.id=p.food_id "
            "WHERE ($3='' OR position(lower($3) in lower(p.id::text))>0 "
            "OR position(lower($3) in lower(COALESCE(f.name,'')))>0 "
            "OR position(lower($3) in lower(m.machine_key))>0) "
            "AND ($4='' OR p.status=$4) "
            "ORDER BY p.created_at DESC,p.id DESC LIMIT $1::integer OFFSET $2::integer", 4, values);
        if (!result || PQresultStatus(result) != PGRES_TUPLES_OK) { if (result) PQclear(result); return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "database_unavailable", "Preparation history is temporarily unavailable."); }
        const char *keys[] = {"id","food_name","started_at","completed_at","duration_seconds","status","machine_id"};
        json_t *response = json_object();
        json_object_set_new(response, "items", result_array(result, 7, keys));
        json_object_set_new(response, "limit", json_integer(limit));
        json_object_set_new(response, "offset", json_integer(offset));
        json_object_set_new(response, "has_more", json_boolean(PQntuples(result) == limit));
        PQclear(result);
        return respond_json(connection, MHD_HTTP_OK, response);
    }

    if (!strcmp(method, MHD_HTTP_METHOD_GET) && !strcmp(url, "/api/v1/preparations/active")) {
        char *user_id = NULL, *username = NULL, *role = NULL;
        auth_access_result access = authorize_request(connection, "preparations:read", &user_id, &username, &role);
        if (access != AUTH_ACCESS_ALLOWED) { free(user_id); free(username); free(role); return authorization_error(connection, access, "You do not have permission to view preparation status."); }
        free(user_id); free(username); free(role);
        PGresult *result = db_exec_params(
            "SELECT p.id::text,COALESCE(f.name,''),m.machine_key,p.status,p.started_at::text,p.updated_at::text "
            "FROM preparation_sessions p JOIN machines m ON m.id=p.machine_id LEFT JOIN foods f ON f.id=p.food_id "
            "WHERE p.status IN ('pending','acknowledged','preparing') ORDER BY p.created_at DESC LIMIT 1",
            0, NULL);
        if (!result || PQresultStatus(result) != PGRES_TUPLES_OK) { if (result) PQclear(result); return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "database_unavailable", "Current preparation status is temporarily unavailable."); }
        const char *keys[] = {"id","food_name","machine_id","status","started_at","updated_at"};
        json_t *response = json_object();
        json_t *items = result_array(result, 6, keys);
        json_object_set_new(response, "items", items);
        PQclear(result);
        return respond_json(connection, MHD_HTTP_OK, response);
    }

    if (!strcmp(method, MHD_HTTP_METHOD_GET) && !strcmp(url, "/api/v1/events")) {
        char *user_id = NULL, *username = NULL, *role = NULL;
        auth_access_result access = authorize_request(connection, "events:read", &user_id, &username, &role);
        if (access != AUTH_ACCESS_ALLOWED) { free(user_id); free(username); free(role); return authorization_error(connection, access, "You do not have permission to view events."); }
        free(username); free(role);
        const char *values[] = {user_id};
        PGresult *result = db_exec_params(
            "SELECT id::text,event_type,title,message,created_at::text,'unknown' FROM notifications n "
            "WHERE n.user_id IS NULL OR n.user_id=$1::uuid "
            "UNION ALL "
            "SELECT id::text,'machine_fault',COALESCE(fault_code,'Machine fault'),message,reported_at::text,severity FROM machine_faults "
            "ORDER BY 5 DESC LIMIT 100", 1, values);
        free(user_id);
        if (!result || PQresultStatus(result) != PGRES_TUPLES_OK) { if (result) PQclear(result); return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "database_unavailable", "Machine events are temporarily unavailable."); }
        const char *keys[] = {"id","type","title","message","timestamp","severity"};
        json_t *response = json_object();
        json_object_set_new(response, "items", result_array(result, 6, keys));
        PQclear(result);
        return respond_json(connection, MHD_HTTP_OK, response);
    }

    if (!strcmp(method, MHD_HTTP_METHOD_POST) && !strcmp(url, "/api/v1/commands")) {
        char *user_id = NULL, *username = NULL, *role = NULL;
        auth_access_result access = authorize_request(connection, "machine:control", &user_id, &username, &role);
        if (access != AUTH_ACCESS_ALLOWED) {
            if (access == AUTH_ACCESS_FORBIDDEN)
                audit(user_id, "machine_command", "blocked_protocol_not_approved");
            free(user_id); free(username); free(role);
            if (access == AUTH_ACCESS_FORBIDDEN)
                return error_json(connection, MHD_HTTP_FORBIDDEN, "control_not_authorized", "Machine control is unavailable until the vendor protocol, supported operations and safety approval are configured.");
            return authorization_error(connection, access, "Machine control is unavailable until the vendor protocol, supported operations and safety approval are configured.");
        }
        audit(user_id, "machine_command", "blocked_protocol_not_implemented");
        free(user_id); free(username); free(role);
        return error_json(connection, MHD_HTTP_SERVICE_UNAVAILABLE, "machine_protocol_unavailable", "No verified machine protocol is configured; no command was sent.");
    }

    return error_json(connection, MHD_HTTP_NOT_FOUND, "not_found", "The requested API route does not exist.");
}

enum MHD_Result request_handler(void *cls, struct MHD_Connection *connection, const char *url,
                                const char *method, const char *version, const char *upload_data,
                                size_t *upload_data_size, void **con_cls) {
    (void)cls; (void)version;
    request_context *context = *con_cls;
    if (!context) {
        context = calloc(1, sizeof(*context));
        if (!context) return MHD_NO;
        *con_cls = context;
        return MHD_YES;
    }
    if (*upload_data_size > 0) {
        if (*upload_data_size > MAX_BODY - context->body_len) {
            *upload_data_size = 0;
            return error_json(connection, MHD_HTTP_CONTENT_TOO_LARGE, "request_too_large", "Request body exceeds the supported size.");
        }
        if (!context->body) {
            context->body = calloc(MAX_BODY + 1, 1);
            if (!context->body) { *upload_data_size = 0; return MHD_NO; }
        }
        memcpy(context->body + context->body_len, upload_data, *upload_data_size);
        context->body_len += *upload_data_size;
        context->body[context->body_len] = '\0';
        *upload_data_size = 0;
        return MHD_YES;
    }
    enum MHD_Result result = route(connection, url, method, context->body);
    fprintf(stdout, "{\"level\":\"info\",\"event\":\"http_request\",\"method\":\"%s\"}\n", method);
    fflush(stdout);
    return result;
}

void request_completed(void *cls, struct MHD_Connection *connection, void **con_cls,
                       enum MHD_RequestTerminationCode code) {
    (void)cls; (void)connection; (void)code;
    request_context *context = *con_cls;
    if (context) {
        if (context->body) {
            OPENSSL_cleanse(context->body, MAX_BODY + 1);
            free(context->body);
        }
        free(context);
        *con_cls = NULL;
    }
}
