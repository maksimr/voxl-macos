.PHONY: build test sign run clean

build test sign:
	./scripts/$@.sh

run: build
	open Voxl.app

clean:
	rm -rf Voxl.app .build
