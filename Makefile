# Equivalente mínimo de proot-distro: binario C basado en chroot (requiere root, sin QEMU).
# Uso: make build && make list && make login
# Argumentos extra de login: make login ARGS='--isolated -e FOO=bar -- /bin/sh'

NAME     ?= alpine
NEWNAME  ?= alpine2
ARCHIVE  ?= alpine-backup.tar.gz
ARGS     ?=
VERSION  ?= dev
REPO     ?= __REPO__
ARCH     ?= x86_64
DIST     := dist
ASSET    := xroot-distro-linux-$(ARCH).tar.gz

# Si se deja vacío, `make build` usa el nombre integrado (xroot-distro.c es la única fuente de URLs).
URL      ?=
# Referencia opcional: solo se usa si se pasa explícitamente a --sha256 o XROOT_DISTRO_SHA256.
SHA256   ?= c5ca053cfe1d85c5b96dff8b9bc57045f7f184a30ffb6b65776409ca90388677

BIN      := xroot-distro
ALIAS    := xd
SRC      := xroot-distro.c
PREFIX   ?= /usr/local
CC       ?= gcc
# Reglas estrictas de compilación y chequeo de tipos (gcc y clang).
CFLAGS   ?= -std=c11 -O2 -Wall -Wextra -Wconversion -Wsign-conversion \
            -Wshadow -Wpedantic -Wformat=2 -Wstrict-prototypes \
            -Wmissing-prototypes -Wcast-qual -Wundef -Werror=format-security \
            -Werror=implicit -Werror=incompatible-pointer-types \
            -Werror=int-conversion
LDLIBS   := -lcurl -lz -llzma -lcrypto

.PHONY: all binaries build list images login remove rename reset backup restore clear-cache tool clean help typecheck lint test release

all: binaries

binaries: $(BIN) $(ALIAS) ## Compila ambos binarios (sin instalar rootfs)

$(BIN): $(SRC)
	$(CC) $(CFLAGS) -o $@ $< $(LDLIBS)

$(ALIAS): $(SRC)
	$(CC) $(CFLAGS) -DPROGRAM_NAME='"xd"' -o $@ $< $(LDLIBS)

build: $(BIN) $(ALIAS) ## Compila el binario e instala el rootfs indicado
	./$(BIN) install -n=$(NAME) $(if $(URL),$(URL),$(NAME))

list: $(BIN) ## Lista contenedores
	./$(BIN) list

images: $(BIN) ## Lista descargas en caché
	./$(BIN) list --images

login: $(BIN) ## Entra como root con /tmp compartido (ARGS= permite añadir flags)
	./$(BIN) login $(NAME) --user root --shared-tmp $(ARGS)

remove: $(BIN) ## Borra contenedor o imagen en caché (¡destruye datos!)
	./$(BIN) remove $(NAME)

rename: $(BIN) ## Renombra el contenedor NAME a NEWNAME
	./$(BIN) rename $(NAME) $(NEWNAME)

reset: $(BIN) ## Reinstala desde su URL original (¡destruye datos!)
	./$(BIN) reset $(NAME)

backup: $(BIN) ## Guarda el contenedor como TAR.gz
	./$(BIN) backup $(NAME) $(ARCHIVE)

restore: $(BIN) ## Restaura desde un TAR.gz (¡destruye datos!)
	./$(BIN) restore $(NAME) $(ARCHIVE)

clear-cache: $(BIN) ## Borra descargas en caché
	./$(BIN) clear-cache

tool: $(BIN) $(ALIAS) ## Instala ambos binarios en $(PREFIX)/bin
	install -m 755 $(BIN) $(PREFIX)/bin/$(BIN)
	install -m 755 $(ALIAS) $(PREFIX)/bin/$(ALIAS)

clean: ## Borra solo el binario compilado
	rm -f $(BIN) $(ALIAS)

help: $(BIN) ## Muestra la ayuda
	@./$(BIN) help

typecheck: ## Chequeo estricto de tipos (gcc y clang si está disponible)
	$(CC) $(CFLAGS) -fsyntax-only $(SRC)
	@if command -v clang >/dev/null 2>&1; then clang $(CFLAGS) -fsyntax-only $(SRC); \
	 elif command -v clang-18 >/dev/null 2>&1; then clang-18 $(CFLAGS) -fsyntax-only $(SRC); fi

lint: $(BIN) typecheck ## Formato, tipos, análisis estático y shellcheck
	clang-format --dry-run --Werror $(SRC)
	clang-tidy $(SRC) -- -I/usr/include/x86_64-linux-gnu
	shellcheck install.sh test.sh

test: $(BIN) $(ALIAS) ## Conjunto completo de pruebas (requiere root)
	bash test.sh

release: binaries ## Prepara artefactos para GitHub Releases en dist/
	@if [ "$(REPO)" = "__REPO__" ]; then \
		echo 'ERROR: define REPO=owner/repo (o pasalo como variable de entorno)'; \
		exit 1; \
	fi
	rm -rf $(DIST)
	mkdir -p $(DIST)/pkg $(DIST)/src
	cp $(BIN) $(ALIAS) $(DIST)/pkg/
	tar -czf $(DIST)/$(ASSET) -C $(DIST)/pkg $(BIN) $(ALIAS)
	cp Makefile xroot-distro.c test.sh README.md .clang-tidy $(DIST)/src/
	tar -czf $(DIST)/xroot-distro-src-$(VERSION).tar.gz -C $(DIST)/src .
	cd $(DIST) && sha256sum $(ASSET) xroot-distro-src-$(VERSION).tar.gz > SHA256SUMS
	rm -rf $(DIST)/pkg $(DIST)/src
	@echo 'Release preparada en $(DIST)/'
