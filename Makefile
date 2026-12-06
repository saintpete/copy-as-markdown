APP_NAME    = Copy as Markdown
INSTALL_DIR ?= $(HOME)/Applications
PBS         = /System/Library/CoreServices/pbs
LSREGISTER  = /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

.PHONY: build test app cli install uninstall clean

## Build everything in debug mode
build:
	swift build

## Run the test suite
test:
	swift test

## Build the universal, ad-hoc signed app bundle into build/
app:
	Scripts/build-app.sh

## Build the command-line converter
cli:
	swift build -c release --product cam
	@echo "cam is at $$(swift build -c release --product cam --show-bin-path)/cam"

## Build, copy into ~/Applications, refresh the Services menu, and open the settings window
install: app
	mkdir -p "$(INSTALL_DIR)"
	rm -rf "$(INSTALL_DIR)/$(APP_NAME).app"
	cp -R "build/$(APP_NAME).app" "$(INSTALL_DIR)/"
	-$(LSREGISTER) -u "$(CURDIR)/build/$(APP_NAME).app"
	-$(LSREGISTER) -f "$(INSTALL_DIR)/$(APP_NAME).app"
	-$(PBS) -flush
	-$(PBS) -update
	open "$(INSTALL_DIR)/$(APP_NAME).app"
	@echo "Installed to $(INSTALL_DIR). Select text anywhere and look in the Services submenu."

uninstall:
	rm -rf "$(INSTALL_DIR)/$(APP_NAME).app"
	-$(PBS) -update

clean:
	rm -rf build .build
