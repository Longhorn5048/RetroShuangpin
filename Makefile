.PHONY: prepare dictionaries test ikeyex

prepare: dictionaries
	xcodegen generate

dictionaries:
	python3 tools/build_dictionary.py data/cc-cedict.txt.gz data/generated

test:
	python3 -m unittest discover -s tests -v

ikeyex: dictionaries
	mkdir -p build
	python3 tools/package_ikeyex.py data/generated build/retroshuangpin-ikeyex_0.3.0_iphoneos-arm.deb
