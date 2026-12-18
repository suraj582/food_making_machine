#include "app.h"
#include <stdio.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>

static PGconn *connection;
static char *connection_string;
static pthread_mutex_t database_mutex = PTHREAD_MUTEX_INITIALIZER;

int db_init(void) {
    const char *dsn = getenv("FM_DATABASE_URL");
    if (!dsn || !*dsn) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"database_config_missing\"}\n");
        return 0;
    }
    connection_string = strdup(dsn);
    if (!connection_string) return 0;
    connection = PQconnectdb(dsn);
    if (!connection || PQstatus(connection) != CONNECTION_OK) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"database_connect_failed\"}\n");
        if (connection) PQfinish(connection);
        connection = NULL;
        free(connection_string);
        connection_string = NULL;
        return 0;
    }
    return 1;
}

void db_close(void) {
    pthread_mutex_lock(&database_mutex);
    if (connection) PQfinish(connection);
    connection = NULL;
    free(connection_string);
    connection_string = NULL;
    pthread_mutex_unlock(&database_mutex);
}

PGresult *db_exec_params(const char *sql, int n, const char *const *values) {
    pthread_mutex_lock(&database_mutex);
    if (!connection && connection_string) connection = PQconnectdb(connection_string);
    else if (connection && PQstatus(connection) != CONNECTION_OK) PQreset(connection);
    if (!connection || PQstatus(connection) != CONNECTION_OK) {
        pthread_mutex_unlock(&database_mutex);
        return NULL;
    }
    PGresult *result = PQexecParams(connection, sql, n, NULL, values, NULL, NULL, 0);
    pthread_mutex_unlock(&database_mutex);
    return result;
}

int db_health(void) {
    PGresult *result = db_exec_params("SELECT 1", 0, NULL);
    if (!result) return 0;
    int ok = PQresultStatus(result) == PGRES_TUPLES_OK;
    PQclear(result);
    return ok;
}

int db_create_user(const char *username, const char *password, const char *role_key) {
    const char *salt_hex = getenv("FM_BOOTSTRAP_SALT");
    (void)salt_hex;
    char encoded[256];
    if (!auth_password_hash(password, encoded, sizeof(encoded))) return 0;
    const char *values[] = {username, encoded, role_key};
    PGresult *result = db_exec_params(
        "INSERT INTO users(username,password_hash,role_id) "
        "SELECT $1,$2,id FROM app_roles WHERE role_key=$3 RETURNING id",
        3, values);
    if (!result) return 0;
    int ok = PQresultStatus(result) == PGRES_TUPLES_OK && PQntuples(result) == 1;
    if (!ok) fprintf(stderr, "{\"level\":\"error\",\"event\":\"bootstrap_user_failed\"}\n");
    PQclear(result);
    return ok;
}
