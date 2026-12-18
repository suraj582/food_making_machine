CC ?= gcc
CPPFLAGS += -Iinclude
CFLAGS ?= -O2 -g
CFLAGS += -std=c11 -D_POSIX_C_SOURCE=200809L -Wall -Wextra -Wpedantic -Wconversion -Wshadow
LDLIBS += -lmicrohttpd -lpq -lmosquitto -ljansson -lssl -lcrypto -lpthread
SOURCES := src/main.c src/http_server.c src/database.c src/auth.c src/mqtt_client.c
OBJECTS := $(patsubst src/%.c,build/%.o,$(SOURCES))

all: build/food-machine-backend

build/food-machine-backend: $(OBJECTS)
	mkdir -p build
	$(CC) $(LDFLAGS) -o $@ $(OBJECTS) $(LDLIBS)

build/%.o: src/%.c include/app.h
	mkdir -p build
	$(CC) $(CPPFLAGS) $(CFLAGS) $$(pkg-config --cflags libmicrohttpd libpq libmosquitto jansson openssl) -c $< -o $@

clean:
	rm -f build/*.o build/food-machine-backend src/*.o

.PHONY: all clean
