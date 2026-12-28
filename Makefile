.PHONY: build test sign init run clean

build test sign:
	./scripts/$@.sh

init:
	git submodule update --init -- HostHelper/voxl

run: build
	open Voxl.app

clean:
	rm -rf Voxl.app .build
