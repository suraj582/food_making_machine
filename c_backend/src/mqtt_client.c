#include "app.h"
#include <mosquitto.h>
#include <arpa/inet.h>
#include <ctype.h>
#include <openssl/evp.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static struct mosquitto *client;
#define MQTT_INBOX_QUEUE_CAPACITY 64
typedef struct {
    char *topic;
    char *payload_base64;
    int qos;
    int retained;
    size_t payload_bytes;
} inbox_message;
static inbox_message inbox_queue[MQTT_INBOX_QUEUE_CAPACITY];
static size_t inbox_head;
static size_t inbox_tail;
static size_t inbox_count;
static pthread_mutex_t inbox_mutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t inbox_ready = PTHREAD_COND_INITIALIZER;
static pthread_t inbox_worker;
static int inbox_worker_started;
static int inbox_worker_stopping;
enum mqtt_connection_state {
    MQTT_NOT_CONFIGURED,
    MQTT_INVALID_CONFIGURATION,
    MQTT_CONNECTING,
    MQTT_CONNECTED,
    MQTT_DISCONNECTED,
    MQTT_CONNECTION_FAILED
};
static atomic_int connection_state = MQTT_NOT_CONFIGURED;
static int library_initialized;

const char *mqtt_status(void) {
    switch (atomic_load_explicit(&connection_state, memory_order_relaxed)) {
        case MQTT_NOT_CONFIGURED: return "not_configured";
        case MQTT_INVALID_CONFIGURATION: return "invalid_configuration";
        case MQTT_CONNECTING: return "connecting";
        case MQTT_CONNECTED: return "connected";
        case MQTT_DISCONNECTED: return "disconnected";
        case MQTT_CONNECTION_FAILED: return "connection_failed";
    }
    return "unknown";
}

static int bool_env(const char *name) {
    const char *value = getenv(name);
    return value && (!strcmp(value, "true") || !strcmp(value, "1") || !strcmp(value, "yes"));
}

static int is_loopback(const char *host) {
    return !strcmp(host, "localhost") || !strcmp(host, "127.0.0.1") || !strcmp(host, "::1");
}

static char *trim(char *text) {
    while (isspace((unsigned char)*text)) text++;
    char *end = text + strlen(text);
    while (end > text && isspace((unsigned char)end[-1])) *--end = '\0';
    return text;
}

static void subscribe_configured_topics(void) {
    const char *configured_topics = getenv("FM_MQTT_SUBSCRIBE_TOPICS");
    if (!configured_topics || !*configured_topics || !client) return;
    char *copy = strdup(configured_topics);
    if (!copy) return;
    char *save = NULL;
    for (char *topic = strtok_r(copy, ",", &save); topic; topic = strtok_r(NULL, ",", &save)) {
        topic = trim(topic);
        if (*topic) {
            int result = mosquitto_subscribe(client, NULL, topic, 1);
            if (result != MOSQ_ERR_SUCCESS) {
                fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_subscribe_failed\",\"code\":%d}\n", result);
            }
        }
    }
    free(copy);
}

static void on_connect(struct mosquitto *mosq, void *userdata, int result) {
    (void)mosq; (void)userdata;
    int is_connected = result == 0;
    atomic_store_explicit(&connection_state, is_connected ? MQTT_CONNECTED : MQTT_CONNECTION_FAILED, memory_order_relaxed);
    if (is_connected) subscribe_configured_topics();
    fprintf(stdout, "{\"level\":\"%s\",\"event\":\"mqtt_connection\",\"state\":\"%s\"}\n",
            is_connected ? "info" : "error", is_connected ? "connected" : "connection_failed");
    fflush(stdout);
}

static void on_disconnect(struct mosquitto *mosq, void *userdata, int result) {
    (void)mosq; (void)userdata; (void)result;
    atomic_store_explicit(&connection_state, MQTT_DISCONNECTED, memory_order_relaxed);
    fprintf(stdout, "{\"level\":\"info\",\"event\":\"mqtt_connection\",\"state\":\"disconnected\"}\n");
    fflush(stdout);
}

static void on_message(struct mosquitto *mosq, void *userdata, const struct mosquitto_message *message) {
    (void)mosq; (void)userdata;
    if (!message || !message->topic) return;
    if (message->payloadlen < 0 || message->payloadlen > 65536) {
        fprintf(stderr, "{\"level\":\"warn\",\"event\":\"mqtt_payload_dropped\",\"reason\":\"size_limit\",\"payload_bytes\":%d}\n", message->payloadlen);
        return;
    }
    if (message->payloadlen > 0 && !message->payload) {
        fprintf(stderr, "{\"level\":\"warn\",\"event\":\"mqtt_payload_dropped\",\"reason\":\"missing_payload_buffer\"}\n");
        return;
    }
    const size_t payload_length = (size_t)message->payloadlen;
    const size_t encoded_length = 4 * ((payload_length + 2) / 3);
    char *payload_base64 = malloc(encoded_length + 1);
    if (!payload_base64) return;
    static const unsigned char empty_payload = 0;
    const unsigned char *payload = message->payload ? message->payload : &empty_payload;
    int encoded = EVP_EncodeBlock((unsigned char *)payload_base64, payload, message->payloadlen);
    if (encoded < 0 || (size_t)encoded != encoded_length) {
        free(payload_base64);
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_payload_encode_failed\"}\n");
        return;
    }
    payload_base64[encoded_length] = '\0';
    char *topic = strdup(message->topic);
    if (!topic) {
        free(payload_base64);
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_inbox_enqueue_failed\",\"reason\":\"allocation\"}\n");
        return;
    }
    pthread_mutex_lock(&inbox_mutex);
    if (inbox_worker_stopping || inbox_count == MQTT_INBOX_QUEUE_CAPACITY) {
        pthread_mutex_unlock(&inbox_mutex);
        free(topic);
        free(payload_base64);
        fprintf(stderr, "{\"level\":\"warn\",\"event\":\"mqtt_inbox_message_dropped\",\"reason\":\"queue_full_or_stopping\"}\n");
        return;
    }
    inbox_queue[inbox_tail] = (inbox_message){
        .topic = topic,
        .payload_base64 = payload_base64,
        .qos = message->qos,
        .retained = message->retain ? 1 : 0,
        .payload_bytes = payload_length,
    };
    inbox_tail = (inbox_tail + 1) % MQTT_INBOX_QUEUE_CAPACITY;
    inbox_count++;
    pthread_cond_signal(&inbox_ready);
    pthread_mutex_unlock(&inbox_mutex);
}

static void *inbox_worker_main(void *unused) {
    (void)unused;
    for (;;) {
        pthread_mutex_lock(&inbox_mutex);
        while (inbox_count == 0 && !inbox_worker_stopping)
            pthread_cond_wait(&inbox_ready, &inbox_mutex);
        if (inbox_count == 0 && inbox_worker_stopping) {
            pthread_mutex_unlock(&inbox_mutex);
            return NULL;
        }
        inbox_message message = inbox_queue[inbox_head];
        inbox_queue[inbox_head] = (inbox_message){0};
        inbox_head = (inbox_head + 1) % MQTT_INBOX_QUEUE_CAPACITY;
        inbox_count--;
        pthread_mutex_unlock(&inbox_mutex);

        char qos[4], retained[2];
        snprintf(qos, sizeof(qos), "%d", message.qos);
        snprintf(retained, sizeof(retained), "%d", message.retained);
        const char *values[] = {message.topic, message.payload_base64, qos, retained};
        PGresult *result = db_exec_params(
            "INSERT INTO machine_message_inbox(source_topic,payload_text,payload_base64,qos,retained) VALUES($1,NULL,$2,$3::smallint,$4::boolean)",
            4, values);
        if (!result || PQresultStatus(result) != PGRES_COMMAND_OK) {
            fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_inbox_write_failed\",\"payload_bytes\":%zu}\n", message.payload_bytes);
        } else {
            fprintf(stdout, "{\"level\":\"info\",\"event\":\"mqtt_message_stored\",\"payload_bytes\":%zu}\n", message.payload_bytes);
            fflush(stdout);
        }
        if (result) PQclear(result);
        free(message.topic);
        free(message.payload_base64);
    }
}

int mqtt_init(void) {
    const char *host = getenv("FM_MQTT_HOST");
    if (!host || !*host) {
        atomic_store_explicit(&connection_state, MQTT_NOT_CONFIGURED, memory_order_relaxed);
        return 1;
    }
    atomic_store_explicit(&connection_state, MQTT_INVALID_CONFIGURATION, memory_order_relaxed);
    const char *topics = getenv("FM_MQTT_SUBSCRIBE_TOPICS");
    if (!topics || !*topics) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_config_invalid\",\"reason\":\"explicit_topic_list_required\"}\n");
        return 1;
    }
    int tls = bool_env("FM_MQTT_TLS");
    if (!tls && (!is_loopback(host) || !bool_env("FM_MQTT_ALLOW_PLAINTEXT_LOCAL"))) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_config_invalid\",\"reason\":\"tls_required_for_nonlocal_broker\"}\n");
        return 1;
    }
    int port = 1883;
    const char *port_text = getenv("FM_MQTT_PORT");
    if (port_text) { int parsed = atoi(port_text); if (parsed > 0 && parsed <= 65535) port = parsed; }
    const char *client_id = getenv("FM_MQTT_CLIENT_ID");
    if (!client_id || !*client_id) client_id = "food-machine-backend";

    if (mosquitto_lib_init() != MOSQ_ERR_SUCCESS) {
        atomic_store_explicit(&connection_state, MQTT_CONNECTION_FAILED, memory_order_relaxed);
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_library_init_failed\"}\n");
        return 1;
    }
    library_initialized = 1;
    pthread_mutex_lock(&inbox_mutex);
    inbox_worker_stopping = 0;
    pthread_mutex_unlock(&inbox_mutex);
    if (pthread_create(&inbox_worker, NULL, inbox_worker_main, NULL) != 0) {
        atomic_store_explicit(&connection_state, MQTT_CONNECTION_FAILED, memory_order_relaxed);
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_inbox_worker_start_failed\"}\n");
        return 1;
    }
    inbox_worker_started = 1;
    client = mosquitto_new(client_id, true, NULL);
    if (!client) {
        atomic_store_explicit(&connection_state, MQTT_CONNECTION_FAILED, memory_order_relaxed);
        return 1;
    }
    const char *username = getenv("FM_MQTT_USERNAME");
    const char *password = getenv("FM_MQTT_PASSWORD");
    int has_username = username && *username;
    int has_password = password && *password;
    if (has_username != has_password) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_config_invalid\",\"reason\":\"credentials_incomplete\"}\n");
        return 1;
    }
    if (has_username) {
        if (mosquitto_username_pw_set(client, username, password) != MOSQ_ERR_SUCCESS) {
            fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_config_invalid\",\"reason\":\"credentials_incomplete\"}\n");
            return 1;
        }
    } else if (tls || !is_loopback(host) || !bool_env("FM_MQTT_ALLOW_PLAINTEXT_LOCAL")) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_config_invalid\",\"reason\":\"credentials_required\"}\n");
        return 1;
    }
    if (tls) {
        const char *ca = getenv("FM_MQTT_CA_CERT");
        if (mosquitto_tls_set(client, ca && *ca ? ca : NULL, NULL, NULL, NULL, NULL) != MOSQ_ERR_SUCCESS) {
            fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_tls_setup_failed\"}\n");
            return 1;
        }
        if (mosquitto_tls_opts_set(client, 1, "tlsv1.2", NULL) != MOSQ_ERR_SUCCESS) {
            fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_tls_options_failed\"}\n");
            return 1;
        }
    }
    mosquitto_connect_callback_set(client, on_connect);
    mosquitto_disconnect_callback_set(client, on_disconnect);
    mosquitto_message_callback_set(client, on_message);
    mosquitto_reconnect_delay_set(client, 1, 30, true);
    atomic_store_explicit(&connection_state, MQTT_CONNECTING, memory_order_relaxed);
    int result = mosquitto_connect_async(client, host, port, 30);
    if (result != MOSQ_ERR_SUCCESS) {
        atomic_store_explicit(&connection_state, MQTT_CONNECTION_FAILED, memory_order_relaxed);
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_connect_start_failed\",\"code\":%d}\n", result);
        return 1;
    }
    if (mosquitto_loop_start(client) != MOSQ_ERR_SUCCESS) {
        atomic_store_explicit(&connection_state, MQTT_CONNECTION_FAILED, memory_order_relaxed);
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"mqtt_loop_start_failed\"}\n");
        return 1;
    }
    return 1;
}

void mqtt_shutdown(void) {
    if (client) {
        mosquitto_disconnect(client);
        mosquitto_loop_stop(client, true);
        mosquitto_destroy(client);
        client = NULL;
    }
    if (inbox_worker_started) {
        pthread_mutex_lock(&inbox_mutex);
        inbox_worker_stopping = 1;
        pthread_cond_broadcast(&inbox_ready);
        pthread_mutex_unlock(&inbox_mutex);
        pthread_join(inbox_worker, NULL);
        inbox_worker_started = 0;
    }
    if (library_initialized) mosquitto_lib_cleanup();
    library_initialized = 0;
    atomic_store_explicit(&connection_state, MQTT_NOT_CONFIGURED, memory_order_relaxed);
}
