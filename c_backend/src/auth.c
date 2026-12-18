#include "app.h"
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/rand.h>
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define PBKDF2_ROUNDS 210000
#define HASH_BYTES 32
#define TOKEN_BYTES 32

static void to_hex(const unsigned char *input, size_t length, char *output) {
    static const char digits[] = "0123456789abcdef";
    for (size_t i = 0; i < length; i++) {
        output[i * 2] = digits[input[i] >> 4];
        output[i * 2 + 1] = digits[input[i] & 15];
    }
    output[length * 2] = '\0';
}

static int from_hex(const char *input, unsigned char *output, size_t length) {
    if (strlen(input) != length * 2) return 0;
    for (size_t i = 0; i < length; i++) {
        unsigned int value;
        if (sscanf(input + i * 2, "%2x", &value) != 1) return 0;
        output[i] = (unsigned char)value;
    }
    return 1;
}

int auth_password_hash(const char *password, char *output, size_t output_size) {
    unsigned char salt[16], hash[HASH_BYTES];
    char salt_hex[33], hash_hex[HASH_BYTES * 2 + 1];
    if (RAND_bytes(salt, sizeof(salt)) != 1) return 0;
    if (PKCS5_PBKDF2_HMAC(password, (int)strlen(password), salt, sizeof(salt), PBKDF2_ROUNDS, EVP_sha256(), sizeof(hash), hash) != 1) return 0;
    to_hex(salt, sizeof(salt), salt_hex);
    to_hex(hash, sizeof(hash), hash_hex);
    int written = snprintf(output, output_size, "pbkdf2_sha256$%d$%s$%s", PBKDF2_ROUNDS, salt_hex, hash_hex);
    OPENSSL_cleanse(hash, sizeof(hash));
    OPENSSL_cleanse(salt, sizeof(salt));
    return written > 0 && (size_t)written < output_size;
}

static int verify_password(const char *password, const char *stored) {
    char copy[256], *save = NULL;
    if (!stored || strlen(stored) >= sizeof(copy)) return 0;
    memcpy(copy, stored, strlen(stored) + 1);
    char *algorithm = strtok_r(copy, "$", &save);
    char *rounds_text = strtok_r(NULL, "$", &save);
    char *salt_text = strtok_r(NULL, "$", &save);
    char *hash_text = strtok_r(NULL, "$", &save);
    if (!algorithm || strcmp(algorithm, "pbkdf2_sha256") || !rounds_text || !salt_text || !hash_text || strtok_r(NULL, "$", &save)) return 0;
    char *end = NULL;
    long rounds = strtol(rounds_text, &end, 10);
    if (!end || *end || rounds < 100000 || rounds > 1000000) return 0;
    unsigned char salt[16], expected[HASH_BYTES], actual[HASH_BYTES];
    if (!from_hex(salt_text, salt, sizeof(salt)) || !from_hex(hash_text, expected, sizeof(expected))) return 0;
    int ok = PKCS5_PBKDF2_HMAC(password, (int)strlen(password), salt, sizeof(salt), (int)rounds, EVP_sha256(), sizeof(actual), actual) == 1 &&
             CRYPTO_memcmp(expected, actual, sizeof(actual)) == 0;
    OPENSSL_cleanse(expected, sizeof(expected));
    OPENSSL_cleanse(actual, sizeof(actual));
    OPENSSL_cleanse(salt, sizeof(salt));
    return ok;
}

static void perform_dummy_password_work(const char *password) {
    unsigned char salt[16] = {0};
    unsigned char output[HASH_BYTES];
    const char *input = password ? password : "";
    (void)PKCS5_PBKDF2_HMAC(input, (int)strlen(input), salt, sizeof(salt),
                            PBKDF2_ROUNDS, EVP_sha256(), sizeof(output), output);
    OPENSSL_cleanse(output, sizeof(output));
    OPENSSL_cleanse(salt, sizeof(salt));
}

static void token_hash(const char *token, char output[65]) {
    unsigned char digest[EVP_MAX_MD_SIZE];
    unsigned int length = 0;
    EVP_Digest(token, strlen(token), digest, &length, EVP_sha256(), NULL);
    to_hex(digest, length, output);
    OPENSSL_cleanse(digest, sizeof(digest));
}

static int record_login_denied(const char *user_id, const char *username) {
    const char *values[] = {user_id, username};
    PGresult *result = db_exec_params(
        "WITH failed AS ("
        "UPDATE users SET failed_login_count=CASE WHEN failed_login_count>=4 THEN 0 ELSE failed_login_count+1 END,"
        "locked_until=CASE WHEN failed_login_count>=4 THEN now()+interval '15 minutes' ELSE locked_until END,"
        "updated_at=now() WHERE id=NULLIF($1,'')::uuid RETURNING id) "
        "INSERT INTO audit_logs(user_id,action,outcome,metadata) "
        "VALUES(NULLIF($1,'')::uuid,'user_login','denied',jsonb_build_object('username',$2::text))",
        2, values);
    int ok = result && PQresultStatus(result) == PGRES_COMMAND_OK;
    if (result) PQclear(result);
    return ok;
}

static int valid_username(const char *username) {
    size_t length = strlen(username);
    if (length < 3 || length > 64) return 0;
    for (size_t i = 0; i < length; i++) {
        unsigned char c = (unsigned char)username[i];
        if (!isalnum(c) && c != '.' && c != '_' && c != '-') return 0;
    }
    return 1;
}

auth_login_result auth_login(const char *username, const char *password, char **token, json_t **user) {
    if (!valid_username(username) || !password || !*password || strlen(password) > 256 || !token || !user)
        return AUTH_LOGIN_INVALID;
    *token = NULL;
    *user = NULL;
    const char *lookup[] = {username};
    PGresult *found = db_exec_params(
        "SELECT u.id,u.password_hash,r.role_key,u.disabled_at IS NOT NULL,"
        "COALESCE(u.locked_until > now(),false) "
        "FROM users u JOIN app_roles r ON r.id=u.role_id WHERE u.username=$1",
        1, lookup);
    if (!found || PQresultStatus(found) != PGRES_TUPLES_OK) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"auth_login_lookup_failed\"}\n");
        if (found) PQclear(found);
        return AUTH_LOGIN_UNAVAILABLE;
    }
    if (PQntuples(found) == 0) {
        PQclear(found);
        perform_dummy_password_work(password);
        return record_login_denied("", username) ? AUTH_LOGIN_INVALID : AUTH_LOGIN_UNAVAILABLE;
    }
    char user_id[64], role[64], stored[256];
    snprintf(user_id, sizeof(user_id), "%s", PQgetvalue(found, 0, 0));
    snprintf(stored, sizeof(stored), "%s", PQgetvalue(found, 0, 1));
    snprintf(role, sizeof(role), "%s", PQgetvalue(found, 0, 2));
    int disabled = strcmp(PQgetvalue(found, 0, 3), "t") == 0;
    int locked = strcmp(PQgetvalue(found, 0, 4), "t") == 0;
    PQclear(found);
    int password_matches = verify_password(password, stored);
    if (disabled || locked || !password_matches) {
        OPENSSL_cleanse(stored, sizeof(stored));
        return record_login_denied(user_id, username) ? AUTH_LOGIN_INVALID : AUTH_LOGIN_UNAVAILABLE;
    }
    unsigned char random[TOKEN_BYTES];
    char raw_token[TOKEN_BYTES * 2 + 1], digest[65];
    if (RAND_bytes(random, sizeof(random)) != 1) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"auth_token_generation_failed\"}\n");
        OPENSSL_cleanse(stored, sizeof(stored));
        return AUTH_LOGIN_UNAVAILABLE;
    }
    to_hex(random, sizeof(random), raw_token);
    OPENSSL_cleanse(random, sizeof(random));
    token_hash(raw_token, digest);
    char *issued_token = strdup(raw_token);
    OPENSSL_cleanse(raw_token, sizeof(raw_token));
    if (!issued_token) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"auth_token_allocation_failed\"}\n");
        OPENSSL_cleanse(stored, sizeof(stored));
        OPENSSL_cleanse(digest, sizeof(digest));
        return AUTH_LOGIN_UNAVAILABLE;
    }
    const char *session_values[] = {user_id, digest, username, stored};
    PGresult *created = db_exec_params(
        "WITH reset AS ("
        "UPDATE users SET failed_login_count=0,locked_until=NULL,updated_at=now() "
        "WHERE id=$1 AND password_hash=$4 AND disabled_at IS NULL "
        "AND (locked_until IS NULL OR locked_until<=now()) RETURNING id),"
        "created AS ("
        "INSERT INTO user_sessions(user_id,token_hash,expires_at) "
        "SELECT id,$2,now()+interval '8 hours' FROM reset RETURNING user_id),"
        "audited AS ("
        "INSERT INTO audit_logs(user_id,action,outcome,metadata) "
        "SELECT user_id,'user_login','success',jsonb_build_object('username',$3::text) FROM created) "
        "SELECT user_id FROM created",
        4, session_values);
    int query_ok = created && PQresultStatus(created) == PGRES_TUPLES_OK;
    int created_ok = query_ok && PQntuples(created) == 1;
    if (!created_ok) {
        const char *sqlstate = created ? PQresultErrorField(created, PG_DIAG_SQLSTATE) : NULL;
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"auth_session_creation_failed\",\"sqlstate\":\"%s\"}\n",
                sqlstate ? sqlstate : "none");
        if (created) PQclear(created);
        OPENSSL_cleanse(stored, sizeof(stored));
        OPENSSL_cleanse(digest, sizeof(digest));
        OPENSSL_cleanse(issued_token, strlen(issued_token));
        free(issued_token);
        if (!query_ok) return AUTH_LOGIN_UNAVAILABLE;
        return record_login_denied(user_id, username) ? AUTH_LOGIN_INVALID : AUTH_LOGIN_UNAVAILABLE;
    }
    PQclear(created);
    OPENSSL_cleanse(stored, sizeof(stored));
    OPENSSL_cleanse(digest, sizeof(digest));
    *token = issued_token;
    json_t *result = json_object();
    json_object_set_new(result, "id", json_string(user_id));
    json_object_set_new(result, "username", json_string(username));
    json_object_set_new(result, "role", json_string(role));
    *user = result;
    return AUTH_LOGIN_SUCCESS;
}

int auth_lookup_identity(const char *token, char **user_id, char **username, char **role) {
    if (!token || strlen(token) != TOKEN_BYTES * 2) return 0;
    char digest[65];
    token_hash(token, digest);
    const char *values[] = {digest};
    PGresult *result = db_exec_params(
        "SELECT u.id,u.username,r.role_key FROM user_sessions s "
        "JOIN users u ON u.id=s.user_id JOIN app_roles r ON r.id=u.role_id "
        "WHERE s.token_hash=$1 AND s.revoked_at IS NULL AND s.expires_at>now() AND u.disabled_at IS NULL",
        1, values);
    if (!result || PQresultStatus(result) != PGRES_TUPLES_OK || PQntuples(result) != 1) {
        if (result) PQclear(result);
        OPENSSL_cleanse(digest, sizeof(digest));
        return 0;
    }
    *user_id = strdup(PQgetvalue(result, 0, 0));
    *username = strdup(PQgetvalue(result, 0, 1));
    *role = strdup(PQgetvalue(result, 0, 2));
    PQclear(result);
    OPENSSL_cleanse(digest, sizeof(digest));
    if (!*user_id || !*username || !*role) {
        free(*user_id); free(*username); free(*role);
        *user_id = NULL; *username = NULL; *role = NULL;
        return 0;
    }
    return 1;
}

auth_access_result auth_authorize(const char *token, const char *permission,
                                  char **user_id, char **username, char **role) {
    if (!token || strlen(token) != TOKEN_BYTES * 2)
        return AUTH_ACCESS_UNAUTHENTICATED;
    char digest[65];
    token_hash(token, digest);
    const char *values[] = {digest, permission};
    PGresult *result = db_exec_params(
        "SELECT u.id,u.username,r.role_key,EXISTS(SELECT 1 FROM app_role_permissions rp "
        "WHERE rp.role_id=r.id AND rp.permission_key=$2) "
        "FROM user_sessions s "
        "JOIN users u ON u.id=s.user_id JOIN app_roles r ON r.id=u.role_id "
        "WHERE s.token_hash=$1 AND s.revoked_at IS NULL AND s.expires_at>now() AND u.disabled_at IS NULL",
        2, values);
    if (!result || PQresultStatus(result) != PGRES_TUPLES_OK) {
        if (result) PQclear(result);
        OPENSSL_cleanse(digest, sizeof(digest));
        return AUTH_ACCESS_UNAVAILABLE;
    }
    if (PQntuples(result) != 1) {
        PQclear(result);
        OPENSSL_cleanse(digest, sizeof(digest));
        return AUTH_ACCESS_UNAUTHENTICATED;
    }
    *user_id = strdup(PQgetvalue(result, 0, 0));
    *username = strdup(PQgetvalue(result, 0, 1));
    *role = strdup(PQgetvalue(result, 0, 2));
    int permitted = strcmp(PQgetvalue(result, 0, 3), "t") == 0;
    PQclear(result);
    OPENSSL_cleanse(digest, sizeof(digest));
    if (!*user_id || !*username || !*role) {
        free(*user_id); free(*username); free(*role);
        *user_id = NULL; *username = NULL; *role = NULL;
        return AUTH_ACCESS_UNAVAILABLE;
    }
    return permitted ? AUTH_ACCESS_ALLOWED : AUTH_ACCESS_FORBIDDEN;
}

void auth_logout(const char *token) {
    if (!token || strlen(token) != TOKEN_BYTES * 2) return;
    char digest[65];
    token_hash(token, digest);
    const char *values[] = {digest};
    PGresult *result = db_exec_params("UPDATE user_sessions SET revoked_at=now() WHERE token_hash=$1 AND revoked_at IS NULL", 1, values);
    if (result) PQclear(result);
    OPENSSL_cleanse(digest, sizeof(digest));
}

auth_change_result auth_change_password(const char *token, const char *current_password, const char *new_password) {
    if (!token || strlen(token) != TOKEN_BYTES * 2 || !current_password || !new_password ||
        strlen(new_password) < 12 || strlen(new_password) > 256) return AUTH_CHANGE_INVALID;
    char digest[65];
    token_hash(token, digest);
    const char *lookup[] = {digest};
    PGresult *user = db_exec_params(
        "SELECT u.id,u.password_hash FROM user_sessions s JOIN users u ON u.id=s.user_id "
        "WHERE s.token_hash=$1 AND s.revoked_at IS NULL AND s.expires_at>now() AND u.disabled_at IS NULL",
        1, lookup);
    if (!user || PQresultStatus(user) != PGRES_TUPLES_OK || PQntuples(user) != 1) {
        int unavailable = !user || (user && PQresultStatus(user) != PGRES_TUPLES_OK);
        if (user) PQclear(user);
        OPENSSL_cleanse(digest, sizeof(digest));
        return unavailable ? AUTH_CHANGE_UNAVAILABLE : AUTH_CHANGE_UNAUTHORIZED;
    }
    char user_id[64], existing_hash[256];
    snprintf(user_id, sizeof(user_id), "%s", PQgetvalue(user, 0, 0));
    snprintf(existing_hash, sizeof(existing_hash), "%s", PQgetvalue(user, 0, 1));
    PQclear(user);
    if (!verify_password(current_password, existing_hash)) {
        OPENSSL_cleanse(existing_hash, sizeof(existing_hash));
        OPENSSL_cleanse(digest, sizeof(digest));
        return AUTH_CHANGE_INVALID;
    }
    char replacement[256];
    if (!auth_password_hash(new_password, replacement, sizeof(replacement))) {
        OPENSSL_cleanse(existing_hash, sizeof(existing_hash));
        OPENSSL_cleanse(digest, sizeof(digest));
        return AUTH_CHANGE_UNAVAILABLE;
    }
    const char *update_values[] = {user_id, replacement, digest, existing_hash};
    PGresult *updated = db_exec_params(
        "WITH updated AS ("
        "UPDATE users SET password_hash=$2,password_changed_at=now(),failed_login_count=0,locked_until=NULL,updated_at=now() "
        "WHERE id=$1 AND password_hash=$4 RETURNING id),"
        "revoked AS ("
        "UPDATE user_sessions SET revoked_at=now() WHERE user_id IN (SELECT id FROM updated) "
        "AND token_hash<>$3 AND revoked_at IS NULL RETURNING id),"
        "audited AS ("
        "INSERT INTO audit_logs(user_id,action,outcome) "
        "SELECT id,'password_changed','success' FROM updated) "
        "SELECT id FROM updated",
        4, update_values);
    int unavailable = !updated || PQresultStatus(updated) != PGRES_TUPLES_OK;
    auth_change_result status = unavailable ? AUTH_CHANGE_UNAVAILABLE :
        (PQntuples(updated) == 1 ? AUTH_CHANGE_SUCCESS : AUTH_CHANGE_CONFLICT);
    if (updated) PQclear(updated);
    OPENSSL_cleanse(existing_hash, sizeof(existing_hash));
    OPENSSL_cleanse(replacement, sizeof(replacement));
    OPENSSL_cleanse(digest, sizeof(digest));
    return status;
}
