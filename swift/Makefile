# Fetches and checks everything the voice package links against.
#
#   make bootstrap   xcframeworks and espeak-ng-data, ready for Xcode
#   make verify      what bootstrap produced is arm64 and self-contained
#   make models      the 337MB of Kokoro weights, into ~/.cache
#   make clean       forget all of it
#
# Xcode cannot run this before it resolves a package, so bootstrap is a
# prerequisite rather than a build step. The package says so plainly when it
# is missing, which beats a link error.
include sources.mk

VENDOR := vendor
BUILD := $(VENDOR)/build
FRAMEWORKS := Frameworks
CURL := curl -fsSL --retry 3

# Serial, so that `checksums` is finished before anything is unpacked.
.NOTPARALLEL:
.PHONY: all bootstrap checksums verify models clean
all: bootstrap

bootstrap: checksums $(FRAMEWORKS)/onnxruntime.xcframework $(FRAMEWORKS)/espeak_ng.xcframework Sources/VoiceSupport/espeak-ng-data
	@echo "bootstrap: ready"

# Everything already downloaded, checked on every run rather than only when
# it was fetched: make will not re-run a rule for a file that already exists,
# so a download verified once would never be looked at again -- and the thing
# this is guarding against is a file that is not what it was.
VENDOR_SUMS := $(VENDOR)/onnxruntime.tgz:$(ORT_SHA) $(VENDOR)/espeakng.whl:$(ESPEAK_SHA)

checksums:
	@for pair in $(VENDOR_SUMS); do \
		file=$${pair%%:*}; want=$${pair##*:}; \
		[ -f "$$file" ] || continue; \
		echo "$$want  $$file" | shasum -a 256 --check --status - || { \
			echo "$$file is not what it was; removing it. Run make again."; \
			rm -f "$$file"; exit 1; }; \
	done

# --- fetching -----------------------------------------------------------
#
# Checked before anything is unpacked. A download that does not match is a
# download that is not what this was tested against, whatever else it is.
define fetch
	@mkdir -p $(VENDOR)
	@test -f $(1) || { echo "fetching $(notdir $(1))"; $(CURL) -o $(1).part $(2) && mv $(1).part $(1); }
	@echo "$(3)  $(1)" | shasum -a 256 --check --status - \
		|| { echo "checksum failed for $(1) -- expected $(3)"; rm -f $(1); exit 1; }
endef

$(VENDOR)/onnxruntime.tgz:
	$(call fetch,$@,$(ORT_URL),$(ORT_SHA))

$(VENDOR)/espeakng.whl:
	$(call fetch,$@,$(ESPEAK_URL),$(ESPEAK_SHA))

# Not stripped: the archive's entries start with "./", so the component
# count is a thing to get wrong. The directory inside is named after the
# version, which is pinned here anyway.
ORT_ROOT := $(BUILD)/onnxruntime/onnxruntime-osx-arm64-$(ORT_VERSION)

$(BUILD)/onnxruntime: $(VENDOR)/onnxruntime.tgz
	@rm -rf $@ && mkdir -p $@
	@tar xzf $< -C $@

$(BUILD)/espeakng: $(VENDOR)/espeakng.whl
	@rm -rf $@ && mkdir -p $@
	@cd $@ && unzip -qo ../../../$<

# --- assembling ---------------------------------------------------------
#
# An xcframework rather than a loose dylib, because Xcode embeds and signs a
# binary target itself. The alternative is what Claude Browse has: a shell
# phase that copies six files, invents their aliases and codesigns each by
# hand, next to a library search path repeated eleven times.
$(FRAMEWORKS)/onnxruntime.xcframework: $(BUILD)/onnxruntime
	@rm -rf $@ && mkdir -p $(FRAMEWORKS)
	@xcodebuild -create-xcframework \
		-library $(ORT_ROOT)/lib/libonnxruntime.$(ORT_VERSION).dylib \
		-headers $(ORT_ROOT)/include \
		-output $@ >/dev/null

$(FRAMEWORKS)/espeak_ng.xcframework: $(BUILD)/espeakng
	@rm -rf $@ && mkdir -p $(FRAMEWORKS)
	@xcodebuild -create-xcframework \
		-library $</espeakng_loader/libespeak-ng.1.dylib \
		-output $@ >/dev/null

# The data espeak-ng reads its phoneme rules out of. A package resource, so
# Bundle.module finds it and nobody has to guess at a Python site-packages
# directory the way Claude Browse does.
Sources/VoiceSupport/espeak-ng-data: $(BUILD)/espeakng
	@mkdir -p $(dir $@) && rm -rf $@
	@cp -R $</espeakng_loader/espeak-ng-data $@

# --- checking -----------------------------------------------------------
verify: bootstrap
	@fail=0; \
	for lib in $$(find $(FRAMEWORKS) -type f -name "*.dylib"); do \
		archs=$$(lipo -archs $$lib); \
		[ "$$archs" = "arm64" ] || { echo "$$lib is $$archs, not arm64"; fail=1; }; \
		otool -L $$lib | grep -qE "/opt/homebrew|/usr/local/lib" \
			&& { echo "$$lib links something from this machine"; fail=1; }; \
		otool -D $$lib | tail -1 | grep -q "^@rpath/" \
			|| { echo "$$lib is not @rpath-relative"; fail=1; }; \
	done; \
	test -d Sources/VoiceSupport/espeak-ng-data || { echo "espeak-ng-data missing"; fail=1; }; \
	test $$fail -eq 0 && echo "verify: arm64, self-contained, relocatable"

# --- the weights --------------------------------------------------------
models:
	@mkdir -p $(MODELS_DIR)
	$(call fetch,$(MODELS_DIR)/kokoro-v1.0.onnx,$(MODELS_BASE)/kokoro-v1.0.onnx,$(MODEL_SHA))
	$(call fetch,$(MODELS_DIR)/voices-v1.0.bin,$(MODELS_BASE)/voices-v1.0.bin,$(VOICES_SHA))
	@echo "models: in $(MODELS_DIR)"

clean:
	rm -rf $(VENDOR) $(FRAMEWORKS) Sources/VoiceSupport/espeak-ng-data
