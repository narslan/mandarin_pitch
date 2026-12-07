#include <aubio/aubio.h>
#include <erl_nif.h>
#include <string.h>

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

	if(hop_s == 0 || win_s < hop_s || sample_rate == 0) {
		return enif_make_badarg(env);
	}

	aubio_pitch_t* pitch = new_aubio_pitch(method, win_s, hop_s, sample_rate);
	if(!pitch) {
		return enif_make_badarg(env);
	}

	aubio_pitch_set_unit(pitch, "Hz");
	aubio_pitch_set_tolerance(pitch, (smpl_t)tolerance);
	aubio_pitch_set_silence(pitch, (smpl_t)silence_db);

	fvec_t* in = new_fvec(hop_s);
	fvec_t* out = new_fvec(1);

	const float* samples = (const float*)pcm_bin.data;
	size_t total_samples = pcm_bin.size / sizeof(float);
	ERL_NIF_TERM acc = enif_make_list(env, 0);

	for(size_t offset = 0; offset + hop_s <= total_samples; offset += hop_s) {
		memcpy(in->data, samples + offset, hop_s * sizeof(float));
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
	return result;
}

static ERL_NIF_TERM extract_pitch_file(ErlNifEnv* env, int argc, const ERL_NIF_TERM argv[])
{
	char path[4096];
	unsigned int sample_rate, win_s, hop_s;
	char method[32];
	double tolerance, silence_db;

	if(argc != 7 || !enif_get_string(env, argv[0], path, sizeof(path), ERL_NIF_LATIN1) ||
	   !enif_get_uint(env, argv[1], &sample_rate) || !enif_get_uint(env, argv[2], &win_s) ||
	   !enif_get_uint(env, argv[3], &hop_s) ||
	   !enif_get_string(env, argv[4], method, sizeof(method), ERL_NIF_LATIN1) ||
	   !enif_get_double(env, argv[5], &tolerance) || !enif_get_double(env, argv[6], &silence_db)) {
		return enif_make_badarg(env);
	}

	if(hop_s == 0 || win_s < hop_s) {
		return enif_make_badarg(env);
	}

	// Passing sample_rate = 0 tells aubio_source to use the file's native sample rate
	aubio_source_t* source = new_aubio_source(path, sample_rate, hop_s);
	if(!source) {
		return enif_make_tuple2(
		    env, enif_make_atom(env, "error"), enif_make_atom(env, "cannot_open_file"));
	}

	uint_t actual_sr = aubio_source_get_samplerate(source);
	aubio_pitch_t* pitch = new_aubio_pitch(method, win_s, hop_s, actual_sr);
	if(!pitch) {
		del_aubio_source(source);
		return enif_make_badarg(env);
	}

	aubio_pitch_set_unit(pitch, "Hz");
	aubio_pitch_set_tolerance(pitch, (smpl_t)tolerance);
	aubio_pitch_set_silence(pitch, (smpl_t)silence_db);

	fvec_t* in = new_fvec(hop_s);
	fvec_t* out = new_fvec(1);
	ERL_NIF_TERM acc = enif_make_list(env, 0);

	uint_t read = 0;
	size_t total_frames = 0;

	do {
		aubio_source_do(source, in, &read);
		if(read == 0)
			break;

		aubio_pitch_do(pitch, in, out);

		double time_sec = (double)total_frames / (double)actual_sr;
		double hz = (double)fvec_get_sample(out, 0);
		double conf = (double)aubio_pitch_get_confidence(pitch);

		ERL_NIF_TERM frame = enif_make_tuple3(env,
		                                      enif_make_double(env, time_sec),
		                                      enif_make_double(env, hz),
		                                      enif_make_double(env, conf));
		acc = enif_make_list_cell(env, frame, acc);
		total_frames += read;
	} while(read == hop_s);

	del_fvec(in);
	del_fvec(out);
	del_aubio_pitch(pitch);
	del_aubio_source(source);

	ERL_NIF_TERM result;
	enif_make_reverse_list(env, acc, &result);
	return enif_make_tuple2(env, enif_make_atom(env, "ok"), result);
}

static ErlNifFunc nif_funcs[] = {
    {"extract_pitch_nif", 7, extract_pitch, ERL_NIF_DIRTY_JOB_CPU_BOUND},
    {"extract_pitch_file_nif", 7, extract_pitch_file, ERL_NIF_DIRTY_JOB_CPU_BOUND}};

ERL_NIF_INIT(Elixir.MandarinPitch.NIF, nif_funcs, NULL, NULL, NULL, NULL)
