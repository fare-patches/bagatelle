GXI ?= gxi

.PHONY: test
test:
	GERBIL_LOADPATH="$(CURDIR)" $(GXI) -e '(import "test.ss")'
