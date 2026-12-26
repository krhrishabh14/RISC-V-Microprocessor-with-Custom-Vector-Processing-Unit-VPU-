TOP = vector_regfile
SRC = ../rtl/vector_regfile.sv

.PHONY: lint clean
lint:
	verilator --lint-only -sv $(SRC)

clean:
	rm -rf work obj_dir *.vcd
