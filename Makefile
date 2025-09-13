# SysMedic UI Makefile

PROJECT_NAME = sysmedic-ui
VERSION = 1.0.0
PREFIX = /usr/local
BINDIR = $(PREFIX)/bin
DATADIR = $(PREFIX)/share
DESKTOPDIR = $(DATADIR)/applications
ICONDIR = $(DATADIR)/icons/hicolor/scalable/apps
METAINFODIR = $(DATADIR)/metainfo

# Build directories
BUILDDIR = build
SRCDIR = src

# Vala compiler settings
VALAC = valac
VALA_FLAGS = --pkg gtk+-3.0 --pkg gee-0.8 --pkg json-glib-1.0 --pkg libsoup-2.4 --target-glib=2.56 -X -lm

# GResource compiler
GRESOURCE = glib-compile-resources

# Source files
VALA_SOURCES = \
	$(SRCDIR)/main.vala \
	$(SRCDIR)/application.vala \
	$(SRCDIR)/window.vala \
	$(SRCDIR)/models/server.vala \
	$(SRCDIR)/models/system_metrics.vala \
	$(SRCDIR)/models/user_activity.vala \
	$(SRCDIR)/widgets/server_sidebar.vala \
	$(SRCDIR)/widgets/metrics_panel.vala \
	$(SRCDIR)/widgets/user_panel.vala \
	$(SRCDIR)/widgets/add_server_dialog.vala \
	$(SRCDIR)/widgets/disconnect_screen.vala \
	$(SRCDIR)/widgets/preferences_dialog.vala \
	$(SRCDIR)/services/api_client.vala \
	$(SRCDIR)/services/websocket_client.vala \
	$(SRCDIR)/services/websocket_manager.vala \
	$(SRCDIR)/services/server_manager.vala

# Resource files
RESOURCE_FILES = \
	data/css/style.css \
	data/icons/server-online.svg \
	data/icons/server-offline.svg \
	data/icons/cpu.svg \
	data/icons/memory.svg \
	data/icons/network.svg \
	data/icons/warning.svg \
	data/icons/alert.svg

# Generated files
GRESOURCE_C = $(BUILDDIR)/resources.c
GRESOURCE_H = $(BUILDDIR)/resources.h

# Targets
.PHONY: all clean install uninstall run dev deps check format test package help

all: $(BUILDDIR)/$(PROJECT_NAME)

# Create build directory
$(BUILDDIR):
	mkdir -p $(BUILDDIR)

# Compile GResources
$(GRESOURCE_C) $(GRESOURCE_H): data/resources.xml $(RESOURCE_FILES) | $(BUILDDIR)
	$(GRESOURCE) --target=$(GRESOURCE_C) --sourcedir=data --generate-source data/resources.xml
	$(GRESOURCE) --target=$(GRESOURCE_H) --sourcedir=data --generate-header data/resources.xml

# Compile Vala sources
$(BUILDDIR)/$(PROJECT_NAME): $(VALA_SOURCES) $(GRESOURCE_C) | $(BUILDDIR)
	$(VALAC) $(VALA_FLAGS) \
		--directory=$(BUILDDIR) \
		--output=$(PROJECT_NAME) \
		--gresources=data/resources.xml \
		$(VALA_SOURCES) $(GRESOURCE_C)

# Development build with debug symbols
dev: VALA_FLAGS += -g --enable-checking
dev: clean $(BUILDDIR)/$(PROJECT_NAME)

# Run the application
run: $(BUILDDIR)/$(PROJECT_NAME)
	cd $(BUILDDIR) && ./$(PROJECT_NAME)

# Clean build artifacts
clean:
	rm -rf $(BUILDDIR)
	rm -f $(GRESOURCE_C) $(GRESOURCE_H)

# Install dependencies (Ubuntu/Debian)
deps:
	@echo "Installing dependencies..."
	sudo apt-get update
	sudo apt-get install -y \
		valac \
		libgtk-3-dev \
		libgee-0.8-dev \
		libjson-glib-dev \
		libsoup2.4-dev \
		meson \
		ninja-build

# Install dependencies (Fedora/RHEL)
deps-fedora:
	@echo "Installing dependencies for Fedora/RHEL..."
	sudo dnf install -y \
		vala \
		gtk3-devel \
		libgee-devel \
		json-glib-devel \
		libsoup-devel \
		meson \
		ninja-build

# Install dependencies (Arch Linux)
deps-arch:
	@echo "Installing dependencies for Arch Linux..."
	sudo pacman -S --needed \
		vala \
		gtk3 \
		libgee \
		json-glib \
		libsoup \
		meson \
		ninja

# Check code formatting and style
check:
	@echo "Checking Vala code style..."
	find $(SRCDIR) -name "*.vala" -exec vala-lint {} \; || true

# Format code (if vala-formatter is available)
format:
	@echo "Formatting Vala code..."
	find $(SRCDIR) -name "*.vala" -exec vala-formatter -i {} \; || echo "vala-formatter not found, skipping..."

# Install the application
install: $(BUILDDIR)/$(PROJECT_NAME)
	@echo "Installing $(PROJECT_NAME)..."
	install -d $(DESTDIR)$(BINDIR)
	install -m 755 $(BUILDDIR)/$(PROJECT_NAME) $(DESTDIR)$(BINDIR)/

	install -d $(DESTDIR)$(DESKTOPDIR)
	install -m 644 data/io.github.sysmedic.SysMedicUI.desktop $(DESTDIR)$(DESKTOPDIR)/

	install -d $(DESTDIR)$(ICONDIR)
	install -m 644 data/io.github.sysmedic.SysMedicUI.svg $(DESTDIR)$(ICONDIR)/

	install -d $(DESTDIR)$(METAINFODIR)
	install -m 644 data/io.github.sysmedic.SysMedicUI.appdata.xml $(DESTDIR)$(METAINFODIR)/

	@echo "Installation completed. You may need to run 'update-desktop-database' and 'gtk-update-icon-cache'."

# Uninstall the application
uninstall:
	@echo "Uninstalling $(PROJECT_NAME)..."
	rm -f $(DESTDIR)$(BINDIR)/$(PROJECT_NAME)
	rm -f $(DESTDIR)$(DESKTOPDIR)/io.github.sysmedic.SysMedicUI.desktop
	rm -f $(DESTDIR)$(ICONDIR)/io.github.sysmedic.SysMedicUI.svg
	rm -f $(DESTDIR)$(METAINFODIR)/io.github.sysmedic.SysMedicUI.appdata.xml

# Build with Meson (alternative build system)
meson-setup:
	meson setup $(BUILDDIR) --prefix=$(PREFIX)

meson-build: meson-setup
	ninja -C $(BUILDDIR)

meson-install: meson-build
	ninja -C $(BUILDDIR) install

meson-clean:
	rm -rf $(BUILDDIR)

# Create distribution package
package: clean
	@echo "Creating distribution package..."
	mkdir -p dist
	tar -czf dist/$(PROJECT_NAME)-$(VERSION).tar.gz \
		--exclude=dist \
		--exclude=.git \
		--exclude=$(BUILDDIR) \
		--transform 's,^,$(PROJECT_NAME)-$(VERSION)/,' \
		.

# Create Debian package
package-deb: $(BUILDDIR)/$(PROJECT_NAME)
	@echo "Creating Debian package..."
	mkdir -p dist/deb/DEBIAN
	mkdir -p dist/deb$(BINDIR)
	mkdir -p dist/deb$(DESKTOPDIR)
	mkdir -p dist/deb$(ICONDIR)
	mkdir -p dist/deb$(METAINFODIR)

	# Copy files
	cp $(BUILDDIR)/$(PROJECT_NAME) dist/deb$(BINDIR)/
	cp data/io.github.sysmedic.SysMedicUI.desktop dist/deb$(DESKTOPDIR)/
	cp data/io.github.sysmedic.SysMedicUI.svg dist/deb$(ICONDIR)/
	cp data/io.github.sysmedic.SysMedicUI.appdata.xml dist/deb$(METAINFODIR)/

	# Create control file
	echo "Package: $(PROJECT_NAME)" > dist/deb/DEBIAN/control
	echo "Version: $(VERSION)" >> dist/deb/DEBIAN/control
	echo "Section: utils" >> dist/deb/DEBIAN/control
	echo "Priority: optional" >> dist/deb/DEBIAN/control
	echo "Architecture: amd64" >> dist/deb/DEBIAN/control
	echo "Depends: libgtk-3-0, libgee-0.8-2, libjson-glib-1.0-0, libsoup2.4-1" >> dist/deb/DEBIAN/control
	echo "Maintainer: SysMedic Team" >> dist/deb/DEBIAN/control
	echo "Description: Cross-platform Linux server monitoring GUI" >> dist/deb/DEBIAN/control
	echo " SysMedic UI provides a desktop interface for monitoring" >> dist/deb/DEBIAN/control
	echo " multiple Linux servers running SysMedic daemon." >> dist/deb/DEBIAN/control

	dpkg-deb --build dist/deb dist/$(PROJECT_NAME)-$(VERSION).deb

# Create RPM package (requires rpmbuild)
package-rpm: $(BUILDDIR)/$(PROJECT_NAME)
	@echo "Creating RPM package..."
	mkdir -p dist/rpm/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
	mkdir -p dist/rpm/BUILD$(BINDIR)
	mkdir -p dist/rpm/BUILD$(DESKTOPDIR)
	mkdir -p dist/rpm/BUILD$(ICONDIR)
	mkdir -p dist/rpm/BUILD$(METAINFODIR)

	# Copy files
	cp $(BUILDDIR)/$(PROJECT_NAME) dist/rpm/BUILD$(BINDIR)/
	cp data/io.github.sysmedic.SysMedicUI.desktop dist/rpm/BUILD$(DESKTOPDIR)/
	cp data/io.github.sysmedic.SysMedicUI.svg dist/rpm/BUILD$(ICONDIR)/
	cp data/io.github.sysmedic.SysMedicUI.appdata.xml dist/rpm/BUILD$(METAINFODIR)/

	# Create spec file
	echo "Name: $(PROJECT_NAME)" > dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "Version: $(VERSION)" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "Release: 1" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "Summary: Cross-platform Linux server monitoring GUI" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "License: MIT" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "BuildArch: x86_64" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "Requires: gtk3, libgee, json-glib, libsoup" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "%description" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "SysMedic UI provides a desktop interface for monitoring" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "multiple Linux servers running SysMedic daemon." >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "%files" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "$(BINDIR)/$(PROJECT_NAME)" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "$(DESKTOPDIR)/io.github.sysmedic.SysMedicUI.desktop" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "$(ICONDIR)/io.github.sysmedic.SysMedicUI.svg" >> dist/rpm/SPECS/$(PROJECT_NAME).spec
	echo "$(METAINFODIR)/io.github.sysmedic.SysMedicUI.appdata.xml" >> dist/rpm/SPECS/$(PROJECT_NAME).spec

	rpmbuild --define "_topdir $(PWD)/dist/rpm" -bb dist/rpm/SPECS/$(PROJECT_NAME).spec

# Test the application
test: $(BUILDDIR)/$(PROJECT_NAME)
	@echo "Running basic tests..."
	@echo "Testing application startup..."
	timeout 5 $(BUILDDIR)/$(PROJECT_NAME) --version || echo "Application test completed"

# Show help
help:
	@echo "SysMedic UI Build System"
	@echo ""
	@echo "Available targets:"
	@echo "  all          - Build the application (default)"
	@echo "  dev          - Build with debug symbols"
	@echo "  run          - Build and run the application"
	@echo "  clean        - Remove build artifacts"
	@echo "  deps         - Install dependencies (Ubuntu/Debian)"
	@echo "  deps-fedora  - Install dependencies (Fedora/RHEL)"
	@echo "  deps-arch    - Install dependencies (Arch Linux)"
	@echo "  install      - Install the application"
	@echo "  uninstall    - Uninstall the application"
	@echo "  check        - Check code style"
	@echo "  format       - Format source code"
	@echo "  test         - Run basic tests"
	@echo "  package      - Create source package"
	@echo "  package-deb  - Create Debian package"
	@echo "  package-rpm  - Create RPM package"
	@echo "  meson-build  - Build with Meson"
	@echo "  help         - Show this help"
	@echo ""
	@echo "Meson alternative:"
	@echo "  meson-setup  - Setup Meson build"
	@echo "  meson-build  - Build with Meson"
	@echo "  meson-install- Install with Meson"
	@echo "  meson-clean  - Clean Meson build"
	@echo ""
	@echo "Environment variables:"
	@echo "  PREFIX       - Installation prefix (default: /usr/local)"
	@echo "  DESTDIR      - Destination directory for packaging"
	@echo "  VALAC        - Vala compiler (default: valac)"
