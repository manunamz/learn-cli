# make install          link lrn into ~/.local/bin (make sure that's on your PATH)
# make install PREFIX=/usr/local
# make test
PREFIX ?= $(HOME)/.local

install:
	mkdir -p $(PREFIX)/bin
	ln -sf $(CURDIR)/bin/lrn $(PREFIX)/bin/lrn
	@echo "installed: $(PREFIX)/bin/lrn → $(CURDIR)/bin/lrn"

uninstall:
	rm -f $(PREFIX)/bin/lrn

test:
	bash test/run.sh

.PHONY: install uninstall test
