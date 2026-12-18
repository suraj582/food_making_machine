#ifndef FOOD_MACHINE_APP_H
#define FOOD_MACHINE_APP_H

#include <jansson.h>
#include <microhttpd.h>
#include <libpq-fe.h>
#include <stddef.h>
#include <stdio.h>

typedef struct {
    char *body;
    size_t body_len;
} request_context;

typedef enum {
    AUTH_LOGIN_SUCCESS,
    AUTH_LOGIN_INVALID,
    AUTH_LOGIN_UNAVAILABLE
} auth_login_result;

typedef enum {
    AUTH_CHANGE_SUCCESS,
    AUTH_CHANGE_INVALID,
    AUTH_CHANGE_UNAUTHORIZED,
    AUTH_CHANGE_CONFLICT,
    AUTH_CHANGE_UNAVAILABLE
} auth_change_result;

typedef enum {
    AUTH_ACCESS_UNAUTHENTICATED,
    AUTH_ACCESS_FORBIDDEN,
    AUTH_ACCESS_ALLOWED,
    AUTH_ACCESS_UNAVAILABLE
} auth_access_result;

int db_init(void);
void db_close(void);
PGresult *db_exec_params(const char *sql, int n, const char *const *values);
int db_health(void);
int db_create_user(const char *username, const char *password, const char *role_key);
int auth_password_hash(const char *password, char *output, size_t output_size);
int auth_lookup_identity(const char *token, char **user_id, char **username, char **role);
auth_access_result auth_authorize(const char *token, const char *permission,
                                  char **user_id, char **username, char **role);
auth_login_result auth_login(const char *username, const char *password, char **token, json_t **user);
auth_change_result auth_change_password(const char *token, const char *current_password, const char *new_password);
void auth_logout(const char *token);
int mqtt_init(void);
void mqtt_shutdown(void);
const char *mqtt_status(void);
enum MHD_Result request_handler(void *cls, struct MHD_Connection *connection,
                                const char *url, const char *method,
                                const char *version, const char *upload_data,
                                size_t *upload_data_size, void **con_cls);
void request_completed(void *cls, struct MHD_Connection *connection,
                       void **con_cls, enum MHD_RequestTerminationCode code);

#endif
