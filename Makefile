.PHONY: package test
package: test
	python3 build.py
test:
	python3 tests/check.py
	python3 tests/package.py
