package com.qinjian.piano;

final class PitchDetector {
    static final int SAMPLE_RATE = 16000;
    static final int HOP = 256;
    static final int WINDOW = 1024;

    private static final int MIN_PERIOD = SAMPLE_RATE / 4500;
    private static final int MAX_PERIOD = SAMPLE_RATE / 26;
    private static final int COMPARE_LENGTH = WINDOW - MAX_PERIOD;
    private final float[] difference = new float[MAX_PERIOD + 1];
    private int candidate = -1;
    private int candidateFrames;
    private int lastNote = -1;
    private int quietFrames;
    private int cooldown;
    private double previousLevel;
    private double trough;
    private boolean newAttack;
    private double lastLevel;

    int accept(short[] window) {
        double energy = 0;
        for (int i = WINDOW - HOP; i < WINDOW; i++) {
            double sample = window[i];
            energy += sample * sample;
        }
        double level = Math.sqrt(energy / HOP);
        lastLevel = level;
        trough = Math.min(trough, level);
        if (cooldown > 0) cooldown--;
        if (level > 105 && level > previousLevel * 1.28 && level > trough * 1.55) {
            newAttack = true;
        }
        previousLevel = level;

        if (level < 72) {
            candidate = -1;
            candidateFrames = 0;
            if (++quietFrames == 4) {
                lastNote = -1;
                newAttack = false;
            }
            return -1;
        }
        quietFrames = 0;
        int midi = estimate(window);
        if (midi != candidate) {
            candidate = midi;
            candidateFrames = 1;
            return -1;
        }
        if (midi < 0) return -1;
        candidateFrames++;
        if (candidateFrames < 3 || cooldown > 0 || (lastNote == midi && !newAttack)) return -1;

        lastNote = midi;
        newAttack = false;
        trough = level;
        cooldown = 6;
        return midi;
    }

    double lastLevel() { return lastLevel; }

    int estimate(short[] window) {
        float cumulative = 0;
        difference[0] = 1;
        for (int lag = 1; lag <= MAX_PERIOD; lag++) {
            float distance = 0;
            for (int i = 0; i < COMPARE_LENGTH; i++) {
                int delta = window[i] - window[i + lag];
                distance += (float) delta * delta;
            }
            cumulative += distance;
            difference[lag] = cumulative > 0 ? distance * lag / cumulative : 1;
        }
        int period = MIN_PERIOD;
        while (period < MAX_PERIOD - 1 && difference[period] >= .15f) period++;
        if (period >= MAX_PERIOD - 1) return -1;
        while (period < MAX_PERIOD - 1 && difference[period + 1] < difference[period]) period++;
        float left = difference[period - 1];
        float middle = difference[period];
        float right = difference[period + 1];
        float curvature = 2 * (left - 2 * middle + right);
        double refined = period + (curvature > 0 ? (left - right) / curvature : 0);
        double midi = 69 + 12 * Math.log((SAMPLE_RATE / refined) / 440) / Math.log(2);
        int closest = (int) Math.round(midi);
        return closest >= 21 && closest <= 108 && Math.abs(closest - midi) <= .45 ? closest : -1;
    }
}

