SHELL := /bin/bash

.PHONY: install check uninstall tag

install:
	./install.sh

check:
	./check.sh

uninstall:
	./uninstall.sh

tag:
	@test -f VERSION || { echo "Нет файла VERSION" >&2; exit 1; }
	@git tag -a "v$$(cat VERSION)" -m "Release v$$(cat VERSION)"
	@echo "Создан тег v$$(cat VERSION)"
