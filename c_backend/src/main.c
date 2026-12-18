#define _DEFAULT_SOURCE
#include "app.h"
#include <openssl/crypto.h>
#include <microhttpd.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <arpa/inet.h>
#include <sys/socket.h>

static volatile sig_atomic_t shutting_down;

static void handle_signal(int signal_number) {
    (void)signal_number;
    shutting_down = 1;
}

static char *read_password(const char *prompt) {
    char *secret = getpass(prompt);
    return secret ? strdup(secret) : NULL;
}

static int bootstrap_user(const char *username, const char *role_key) {
    if (strlen(username) < 3 || strlen(username) > 64) {
        fprintf(stderr, "Username must contain 3 to 64 characters.\n");
        return 0;
    }
    char *password = read_password("New password (at least 12 characters): ");
    char *confirm = read_password("Repeat password: ");
    if (!password || !confirm || strlen(password) < 12 || strcmp(password, confirm)) {
        fprintf(stderr, "Password confirmation failed or password is too short.\n");
        if (password) { memset(password, 0, strlen(password)); free(password); }
        if (confirm) { memset(confirm, 0, strlen(confirm)); free(confirm); }
        return 0;
    }
    int ok = db_create_user(username, password, role_key);
    memset(password, 0, strlen(password)); free(password);
    memset(confirm, 0, strlen(confirm)); free(confirm);
    if (ok) printf("%s account created.\n", !strcmp(role_key, "admin") ? "Admin" : "Operator");
    return ok;
}

static int bootstrap_user_from_stdin(const char *username, const char *role_key) {
    char *password = NULL, *confirm = NULL;
    size_t password_capacity = 0, confirm_capacity = 0;
    ssize_t password_size = getline(&password, &password_capacity, stdin);
    ssize_t confirm_size = getline(&confirm, &confirm_capacity, stdin);
    if (password_size > 0 && password[password_size - 1] == '\n') password[--password_size] = '\0';
    if (confirm_size > 0 && confirm[confirm_size - 1] == '\n') confirm[--confirm_size] = '\0';
    if (password_size < 12 || password_size != confirm_size || strcmp(password, confirm)) {
        fprintf(stderr, "Password confirmation failed or password is too short.\n");
        if (password) { OPENSSL_cleanse(password, password_capacity); free(password); }
        if (confirm) { OPENSSL_cleanse(confirm, confirm_capacity); free(confirm); }
        return 0;
    }
    int ok = db_create_user(username, password, role_key);
    OPENSSL_cleanse(password, password_capacity); free(password);
    OPENSSL_cleanse(confirm, confirm_capacity); free(confirm);
    if (ok) printf("%s account created.\n", !strcmp(role_key, "admin") ? "Admin" : "Operator");
    return ok;
}

int main(int argc, char **argv) {
    if (!db_init()) return EXIT_FAILURE;
    if ((argc == 3 || argc == 4) && !strcmp(argv[1], "--create-user")) {
        const char *role_key = argc == 4 ? argv[3] : "operator";
        if (strcmp(role_key, "operator") && strcmp(role_key, "admin")) {
            fprintf(stderr, "Role must be operator or admin.\n");
            db_close();
            return EXIT_FAILURE;
        }
        int ok = bootstrap_user(argv[2], role_key);
        db_close();
        return ok ? EXIT_SUCCESS : EXIT_FAILURE;
    }
    if ((argc == 3 || argc == 4) && !strcmp(argv[1], "--create-user-stdin")) {
        const char *role_key = argc == 4 ? argv[3] : "operator";
        if (strcmp(role_key, "operator") && strcmp(role_key, "admin")) {
            fprintf(stderr, "Role must be operator or admin.\n");
            db_close();
            return EXIT_FAILURE;
        }
        int ok = bootstrap_user_from_stdin(argv[2], role_key);
        db_close();
        return ok ? EXIT_SUCCESS : EXIT_FAILURE;
    }

    struct sockaddr_in address;
    memset(&address, 0, sizeof(address));
    address.sin_family = AF_INET;
    const char *bind_address = getenv("FM_BIND_ADDRESS");
    if (!bind_address || !*bind_address) bind_address = "127.0.0.1";
    if (inet_pton(AF_INET, bind_address, &address.sin_addr) != 1 ||
        (ntohl(address.sin_addr.s_addr) >> 24) != 127) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"bind_address_must_be_loopback\"}\n");
        db_close();
        return EXIT_FAILURE;
    }
    const char *port_text = getenv("FM_HTTP_PORT");
    long port = port_text ? strtol(port_text, NULL, 10) : 8080;
    if (port < 1 || port > 65535) port = 8080;
    address.sin_port = htons((unsigned short)port);

    mqtt_init();
    struct MHD_Daemon *daemon = MHD_start_daemon(
        MHD_USE_INTERNAL_POLLING_THREAD | MHD_USE_ERROR_LOG,
        (uint16_t)port, NULL, NULL, &request_handler, NULL,
        MHD_OPTION_SOCK_ADDR, (struct sockaddr *)&address,
        MHD_OPTION_NOTIFY_COMPLETED, &request_completed, NULL,
        MHD_OPTION_CONNECTION_TIMEOUT, (unsigned int)15,
        MHD_OPTION_PER_IP_CONNECTION_LIMIT, (unsigned int)24,
        MHD_OPTION_CONNECTION_LIMIT, (unsigned int)128,
        MHD_OPTION_END);
    if (!daemon) {
        fprintf(stderr, "{\"level\":\"error\",\"event\":\"http_server_start_failed\"}\n");
        mqtt_shutdown(); db_close();
        return EXIT_FAILURE;
    }
    fprintf(stdout, "{\"level\":\"info\",\"event\":\"backend_started\",\"bind\":\"%s\",\"port\":%ld,\"machine_control_enabled\":false}\n", bind_address, port);
    fflush(stdout);
    struct sigaction action;
    memset(&action, 0, sizeof(action));
    action.sa_handler = handle_signal;
    sigemptyset(&action.sa_mask);
    sigaction(SIGINT, &action, NULL);
    sigaction(SIGTERM, &action, NULL);
    while (!shutting_down) pause();
    MHD_stop_daemon(daemon);
    mqtt_shutdown();
    db_close();
    fprintf(stdout, "{\"level\":\"info\",\"event\":\"backend_stopped\"}\n");
    return EXIT_SUCCESS;
}
