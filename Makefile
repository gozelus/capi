.PHONY: build test app run install clean

CONFIG ?= release

build:
	swift build -c $(CONFIG)

test:
	swift test

app:
	./scripts/build_app.sh $(CONFIG)

run: app
	@pkill -x Capi 2>/dev/null || true
	open dist/Capi.app

install: app
	@pkill -x Capi 2>/dev/null || true
	rm -rf /Applications/Capi.app
	cp -R dist/Capi.app /Applications/Capi.app
	open /Applications/Capi.app

clean:
	rm -rf .build dist
