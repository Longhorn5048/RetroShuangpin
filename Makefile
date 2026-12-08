.PHONY: prepare dictionaries test test-ios6 ikeyex ios6

prepare: dictionaries
	xcodegen generate

dictionaries:
	python3 tools/build_dictionary.py data/cc-cedict.txt.gz data/generated

test:
	python3 -m unittest discover -s tests -v

test-ios6:
	mkdir -p build
	xcrun --sdk macosx clang -Wall -Wextra -Werror -framework Foundation legacy/ios6/ModeRegistry.m tests/test_ios6_registry.m -o build/test-ios6-registry
	build/test-ios6-registry

ikeyex: dictionaries
	mkdir -p build
	python3 tools/package_ikeyex.py data/generated build/retroshuangpin-ikeyex_0.3.0_iphoneos-arm.deb

ios6: dictionaries
	$(MAKE) -C legacy/ios6 package
