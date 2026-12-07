PRIV_DIR := $(MIX_APP_PATH)/priv
NIF_PATH := $(PRIV_DIR)/mandarin_pitch_nif.so
C_SRC := $(shell pwd)/c_src
NIF_SOURCES := $(wildcard $(C_SRC)/*.c $(C_SRC)/*/*.c)

AUBIO_REPO := https://github.com/aubio/aubio
AUBIO_REV  := ad5cf975aed08cc4562dd008cf9f83b12b82ffb8

BUILD_DEPS_DIR := $(MIX_APP_PATH)/_aubio_build
AUBIO_DIR := $(BUILD_DEPS_DIR)/src
AUBIO_SRC := $(AUBIO_DIR)/src
AUBIO_INC := $(BUILD_DEPS_DIR)/include

# Exclude optional backend files that require external libraries (fftw, rubberband, sndfile, avcodec, etc.)
AUBIO_EXCLUDE := \
	$(AUBIO_SRC)/spectral/dct_fftw.c \
	$(AUBIO_SRC)/spectral/dct_ipp.c \
	$(AUBIO_SRC)/spectral/dct_accelerate.c \
	$(AUBIO_SRC)/effects/pitchshift_rubberband.c \
	$(AUBIO_SRC)/effects/timestretch_rubberband.c \
	$(AUBIO_SRC)/io/sink_apple_audio.c \
	$(AUBIO_SRC)/io/source_apple_audio.c \
	$(AUBIO_SRC)/io/utils_apple_audio.c \
	$(AUBIO_SRC)/io/audio_unit.c \
	$(AUBIO_SRC)/io/sink_flac.c \
	$(AUBIO_SRC)/io/sink_sndfile.c \
	$(AUBIO_SRC)/io/sink_vorbis.c \
	$(AUBIO_SRC)/io/source_avcodec.c \
	$(AUBIO_SRC)/io/source_sndfile.c

AUBIO_ALL_C := $(wildcard $(AUBIO_SRC)/*.c $(AUBIO_SRC)/*/*.c)
AUBIO_SOURCES := $(filter-out $(AUBIO_EXCLUDE), $(AUBIO_ALL_C))

OBJ_DIR := $(BUILD_DEPS_DIR)/obj
NIF_OBJS := $(patsubst $(C_SRC)/%.c, $(OBJ_DIR)/nif/%.o, $(NIF_SOURCES))
AUBIO_OBJS := $(patsubst $(AUBIO_SRC)/%.c, $(OBJ_DIR)/aubio/%.o, $(AUBIO_SOURCES))

CC ?= gcc
CFLAGS += -O3 -Wall -Wextra -fPIC
CFLAGS += -I$(ERTS_INCLUDE_DIR) -I$(AUBIO_INC) -I$(AUBIO_SRC)
CFLAGS += -DHAVE_STDLIB_H=1 -DHAVE_STDIO_H=1 -DHAVE_MATH_H=1 \
          -DHAVE_STRING_H=1 -DHAVE_ERRNO_H=1 -DHAVE_LIMITS_H=1 \
          -DHAVE_STDARG_H=1 -DHAVE_C99_VARARGS_MACROS=1

LDFLAGS += -lm

ifeq ($(shell uname -s),Darwin)
    LDFLAGS += -shared -undefined dynamic_lookup -flat_namespace
else
    LDFLAGS += -shared
endif

all: $(NIF_PATH)

# 1. Fetch aubio and create <aubio/*.h> header directory
$(AUBIO_SRC)/aubio.h:
	@mkdir -p $(BUILD_DEPS_DIR) $(AUBIO_INC)
	git clone --depth 1 $(AUBIO_REPO) $(AUBIO_DIR)
	cd $(AUBIO_DIR) && git fetch --depth 1 origin $(AUBIO_REV) && git checkout FETCH_HEAD
	ln -sfn $(AUBIO_SRC) $(AUBIO_INC)/aubio

# 2. Compile aubio object files (suppress third-party compiler warnings)
$(OBJ_DIR)/aubio/%.o: $(AUBIO_SRC)/%.c $(AUBIO_SRC)/aubio.h
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -w -c $< -o $@

# 3. Compile NIF object files
$(OBJ_DIR)/nif/%.o: $(C_SRC)/%.c $(AUBIO_SRC)/aubio.h
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c $< -o $@

# 4. Link everything into the final NIF shared library
$(NIF_PATH): $(NIF_OBJS) $(AUBIO_OBJS)
	@mkdir -p $(PRIV_DIR)
	$(CC) $(NIF_OBJS) $(AUBIO_OBJS) -o $(NIF_PATH) $(LDFLAGS)

clean:
	rm -rf $(NIF_PATH) $(BUILD_DEPS_DIR)
