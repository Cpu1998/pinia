package com.qinjian.piano;

import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Handler;
import android.os.Looper;
import android.os.Process;

final class Microphone {
    interface Listener {
        void onInputLevel(double rms);
        void onNote(int midi);
        void onError();
    }

    private static final int CHANNEL = AudioFormat.CHANNEL_IN_MONO;
    private static final int ENCODING = AudioFormat.ENCODING_PCM_16BIT;
    private final Handler main = new Handler(Looper.getMainLooper());
    private Session active;

    boolean start(Listener listener) {
        if (active != null) return true;
        int minimum = AudioRecord.getMinBufferSize(PitchDetector.SAMPLE_RATE, CHANNEL, ENCODING);
        if (minimum <= 0) return false;
        AudioRecord recorder = null;
        try {
            recorder = new AudioRecord(MediaRecorder.AudioSource.MIC,
                PitchDetector.SAMPLE_RATE, CHANNEL, ENCODING,
                Math.max(minimum, PitchDetector.WINDOW * 4));
            recorder.startRecording();
            if (recorder.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING) {
                recorder.release();
                return false;
            }
            Session session = new Session(recorder, listener);
            active = session;
            new Thread(session, "piano-pitch").start();
            return true;
        } catch (RuntimeException error) {
            if (recorder != null) recorder.release();
            return false;
        }
    }

    void stop() {
        Session session = active;
        active = null;
        if (session != null) session.cancel();
    }

    private final class Session implements Runnable {
        private final AudioRecord recorder;
        private final Listener listener;
        private volatile boolean cancelled;

        Session(AudioRecord recorder, Listener listener) {
            this.recorder = recorder;
            this.listener = listener;
        }

        synchronized void cancel() {
            if (cancelled) return;
            cancelled = true;
            try {
                recorder.stop();
            } catch (IllegalStateException ignored) {
                // The read loop owns release.
            }
        }

        @Override public void run() {
            try {
                Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO);
                readNotes();
            } finally {
                synchronized (this) {
                    recorder.release();
                    cancelled = true;
                }
                main.post(() -> {
                    if (active != this) return;
                    active = null;
                    listener.onError();
                });
            }
        }

        private void readNotes() {
            short[] window = new short[PitchDetector.WINDOW];
            PitchDetector detector = new PitchDetector();
            int samples = 0;
            int zeros = 0;
            long lastLevelUpdate = 0;
            while (!cancelled) {
                int remaining = PitchDetector.WINDOW - samples;
                int count = recorder.read(window, samples, remaining);
                if (count < 0) return;
                if (count == 0) {
                    if (++zeros > 3) return;
                    continue;
                }
                zeros = 0;
                samples += count;
                if (samples < PitchDetector.WINDOW) continue;
                int midi = detector.accept(window);
                long now = System.currentTimeMillis();
                if (now - lastLevelUpdate >= 180) {
                    double rms = detector.lastLevel();
                    main.post(() -> {
                        if (active == this) listener.onInputLevel(rms);
                    });
                    lastLevelUpdate = now;
                }
                if (midi >= 0) main.post(() -> {
                    if (active == this) listener.onNote(midi);
                });
                samples -= PitchDetector.HOP;
                System.arraycopy(window, PitchDetector.HOP, window, 0, samples);
            }
        }
    }
}

