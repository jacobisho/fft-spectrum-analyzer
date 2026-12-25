PYTHON ?= python3
SIM    ?=

.PHONY: test plots estimate clean

test:                 ## run every check
	$(PYTHON) python/run_tests.py $(if $(SIM),--sim $(SIM))

plots:                ## redraw the pictures in results/
	$(PYTHON) python/plots.py $(if $(SIM),--sim $(SIM))

estimate:             ## estimate FPGA resources with GHDL and Yosys
	sh tools/estimate.sh 256

clean:
	rm -rf build
