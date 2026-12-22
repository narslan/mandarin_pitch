#define DR_MP3_IMPLEMENTATION
#include "dr_mp3.h"

#include <aubio/aubio.h>
#include <erl_nif.h>
#include <string.h>

static ERL_NIF_TERM make_error_tuple(ErlNifEnv* env, const char* reason)
{
	return enif_make_tuple2(env, enif_make_atom(env, "error"), enif_make_atom(env, reason));
}

static ERL_NIF_TERM run_pitch_analysis(ErlNifEnv* env,
                                       const unsigned char* mono_bytes,
                                       size_t total_samples,
                                       unsigned int sample_rate,
                                       unsigned int win_s,
                                       unsigned int hop_s,
                                       const char* method,
                                       double tolerance,
                                       double silence_db)
{
	if(hop_s == 0 || win_s < hop_s || sample_rate == 0) {
		return make_error_tuple(env, "invalid_params");
	}

	aubio_pitch_t* pitch = new_aubio_pitch(method, win_s, hop_s, sample_rate);
	if(!pitch) {
		return make_error_tuple(env, "invalid_method");
	}

	fvec_t* in = new_fvec(hop_s);
	fvec_t* out = new_fvec(1);
	if(!in || !out) {
		if(in)
			del_fvec(in);
		if(out)
			del_fvec(out);
		del_aubio_pitch(pitch);
		return make_error_tuple(env, "allocation_failed");
	}

	aubio_pitch_set_unit(pitch, "Hz");
	aubio_pitch_set_tolerance(pitch, (smpl_t)tolerance);
	aubio_pitch_set_silence(pitch, (smpl_t)silence_db);

	ERL_NIF_TERM acc = enif_make_list(env, 0);

	for(size_t offset = 0; offset + hop_s <= total_samples; offset += hop_s) {
		memcpy(in->data, mono_bytes + (offset * sizeof(float)), hop_s * sizeof(float));
		aubio_pitch_do(pitch, in, out);

		double time_sec = (double)offset / (double)sample_rate;
		double hz = (double)fvec_get_sample(out, 0);
		double conf = (double)aubio_pitch_get_confidence(pitch);

		ERL_NIF_TERM frame = enif_make_tuple3(env,
		                                      enif_make_double(env, time_sec),
		                                      enif_make_double(env, hz),
		                                      enif_make_double(env, conf));
		acc = enif_make_list_cell(env, frame, acc);
	}

	del_fvec(in);
	del_fvec(out);
	del_aubio_pitch(pitch);

	ERL_NIF_TERM result;
	enif_make_reverse_list(env, acc, &result);
	return enif_make_tuple2(env, enif_make_atom(env, "ok"), result);
}

static ERL_NIF_TERM extract_pitch(ErlNifEnv* env, int argc, const ERL_NIF_TERM argv[])
{
	ErlNifBinary pcm_bin;
	unsigned int sample_rate, win_s, hop_s;
	char method[32];
	double tolerance, silence_db;

	if(argc != 7 || !enif_inspect_binary(env, argv[0], &pcm_bin) ||
	   !enif_get_uint(env, argv[1], &sample_rate) || !enif_get_uint(env, argv[2], &win_s) ||
	   !enif_get_uint(env, argv[3], &hop_s) ||
	   !enif_get_string(env, argv[4], method, sizeof(method), ERL_NIF_LATIN1) ||
	   !enif_get_double(env, argv[5], &tolerance) || !enif_get_double(env, argv[6], &silence_db)) {
		return enif_make_badarg(env);
	}

	size_t total_samples = pcm_bin.size / sizeof(float);

	return run_pitch_analysis(
	    env, pcm_bin.data, total_samples, sample_rate, win_s, hop_s, method, tolerance, silence_db);
}

static ERL_NIF_TERM extract_pitch_file(ErlNifEnv* env, int argc, const ERL_NIF_TERM argv[])
{
	char path[4096];
	unsigned int sample_rate, win_s, hop_s;
	char method[32];
	double tolerance, silence_db;

	if(argc != 7 || !enif_get_string(env, argv[0], path, sizeof(path), ERL_NIF_UTF8) ||
	   !enif_get_uint(env, argv[1], &sample_rate) || !enif_get_uint(env, argv[2], &win_s) ||
	   !enif_get_uint(env, argv[3], &hop_s) ||
	   !enif_get_string(env, argv[4], method, sizeof(method), ERL_NIF_LATIN1) ||
	   !enif_get_double(env, argv[5], &tolerance) || !enif_get_double(env, argv[6], &silence_db)) {
		return enif_make_badarg(env);
	}

	if(hop_s == 0 || win_s < hop_s) {
		return make_error_tuple(env, "invalid_params");
	}

	drmp3_config config;
	drmp3_uint64 total_frames = 0;
	float* interleaved =
	    drmp3_open_file_and_read_pcm_frames_f32(path, &config, &total_frames, NULL);

	if(!interleaved || total_frames == 0 || config.channels == 0) {
		if(interleaved)
			drmp3_free(interleaved, NULL);
		return make_error_tuple(env, "cannot_open_file");
	}

	// Downmix to mono in-place if stereo/multi-channel
	if(config.channels > 1) {
		for(drmp3_uint64 i = 0; i < total_frames; i++) {
			float sum = 0.0f;
			for(drmp3_uint32 ch = 0; ch < config.channels; ch++) {
				sum += interleaved[i * config.channels + ch];
			}
			interleaved[i] = sum / (float)config.channels;
		}
	}

	unsigned int actual_sr = (sample_rate == 0) ? config.sampleRate : sample_rate;
	ERL_NIF_TERM result = run_pitch_analysis(env,
	                                         (const unsigned char*)interleaved,
	                                         (size_t)total_frames,
	                                         actual_sr,
	                                         win_s,
	                                         hop_s,
	                                         method,
	                                         tolerance,
	                                         silence_db);

	drmp3_free(interleaved, NULL);
	return result;
}

static ErlNifFunc nif_funcs[] = {
    {"extract_pitch_nif", 7, extract_pitch, ERL_NIF_DIRTY_JOB_CPU_BOUND},
    {"extract_pitch_file_nif", 7, extract_pitch_file, ERL_NIF_DIRTY_JOB_CPU_BOUND}};

ERL_NIF_INIT(Elixir.MandarinPitch.NIF, nif_funcs, NULL, NULL, NULL, NULL)
