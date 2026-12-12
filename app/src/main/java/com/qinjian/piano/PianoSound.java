package com.qinjian.piano;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.SoundPool;
import android.util.Log;
import android.util.SparseBooleanArray;

final class PianoSound {
    private final SoundPool pool;
    private final int[] samples = new int[24];
    private final SparseBooleanArray ready = new SparseBooleanArray();

    PianoSound(Context context) {
        pool = new SoundPool.Builder()
            .setMaxStreams(12)
            .setAudioAttributes(new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build())
            .build();
        pool.setOnLoadCompleteListener((soundPool, id, status) -> {
            if (status == 0) ready.put(id, true);
        });
        for (int i = 0; i < samples.length; i++) {
            int resource = context.getResources().getIdentifier(
                "piano_" + (60 + i), "raw", context.getPackageName());
            if (resource == 0) {
                Log.e("PianoSound", "Could not find piano sample " + (60 + i));
                continue;
            }
            samples[i] = pool.load(context, resource, 1);
        }
    }

    int play(int midi) {
        if (midi < 60 || midi > 83) return 0;
        int sample = samples[midi - 60];
        return ready.get(sample) ? pool.play(sample, 0.9f, 0.9f, 1, 0, 1) : 0;
    }

    void stop(int stream) {
        if (stream != 0) pool.stop(stream);
    }

    void pause() { pool.autoPause(); }
    void close() { pool.release(); }
}

