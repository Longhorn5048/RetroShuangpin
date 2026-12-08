.PHONY: prepare test

prepare:
	python3 tools/build_dictionary.py data/cc-cedict.txt.gz data/generated
	xcodegen generate

test:
	python3 -m unittest discover -s tests -v
