RELEASE_TARGETS = release\:patch release\:minor release\:major

.PHONY: build test sign init run clean $(RELEASE_TARGETS)

build test sign:
	./scripts/$@.sh

init:
	git submodule update --init -- HostHelper/voxl

run: build
	open Voxl.app

$(RELEASE_TARGETS):
	python3 scripts/release.py $(subst release:,,$@)

clean:
	rm -rf Voxl.app .build
