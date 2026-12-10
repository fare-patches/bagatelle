GXI ?= gxi

.PHONY: test
test:
	$(GXI) -L ./bagatelle.ss test.ss
