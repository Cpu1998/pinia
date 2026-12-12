package com.qinjian.piano;

import java.util.ArrayList;

final class Music {
    private Music() {}

    static final class Note {
        private final int midi;
        private final int finger;
        private final int beats;
        private final int measure;
        private final int beat;

        Note(int midi, int finger, int beats, int measure, int beat) {
            this.midi = midi;
            this.finger = finger;
            this.beats = beats;
            this.measure = measure;
            this.beat = beat;
        }

        int midi() { return midi; }
        int finger() { return finger; }
        int beats() { return beats; }
        int measure() { return measure; }
        int beat() { return beat; }
    }

    static final class Song {
        private final String title;
        private final String description;
        private final int meter;
        private final int tempo;
        private final Note[] notes;

        Song(String title, String description, int meter, int tempo, Note[] notes) {
            this.title = title;
            this.description = description;
            this.meter = meter;
            this.tempo = tempo;
            this.notes = notes;
        }

        String title() { return title; }
        String description() { return description; }
        int meter() { return meter; }
        int tempo() { return tempo; }
        Note[] notes() { return notes; }
    }

    static final Song[] SONGS = {
        song("小星星", "右手入门 · 4/4 拍", 4, 88,
            "C1 C1 G5 G5 | A5 A5 G4:2 | F3 F3 E2 E2 | D1 D1 C1:2 | "
            + "G5 G5 F4 F4 | E3 E3 D2:2 | G5 G5 F4 F4 | E3 E3 D2:2 | "
            + "C1 C1 G5 G5 | A5 A5 G4:2 | F3 F3 E2 E2 | D1 D1 C1:2"),
        song("欢乐颂", "右手入门 · 4/4 拍", 4, 92,
            "E3 E3 F4 G5 | G5 F4 E3 D2 | C1 C1 D2 E3 | E3 D2 D2:2 | "
            + "E3 E3 F4 G5 | G5 F4 E3 D2 | C1 C1 D2 E3 | D2 C1 C1:2 | "
            + "D2 D2 E3 C1 | D2 E3 F4 E3 | C1 D2 E3 F4 | E3 D2 C1 D2 | "
            + "E3 E3 F4 G5 | G5 F4 E3 D2 | C1 C1 D2 E3 | D2 C1 C1:2"),
        song("玛丽有只小羊羔", "右手入门 · 4/4 拍", 4, 92,
            "E3 D2 C1 D2 | E3 E3 E3:2 | D2 D2 D2:2 | E3 G5 G5:2 | "
            + "E3 D2 C1 D2 | E3 E3 E3 E3 | D2 D2 E3 D2 | C1:4")
    };

    static final String[] FINGERS = {"拇指", "食指", "中指", "无名指", "小指"};
    private static final String[] NAMES = {"C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"};
    private static final int[] STAFF_STEPS = {0,0,1,1,2,3,3,4,4,5,5,6};

    private static Song song(String title, String description, int meter, int tempo, String notation) {
        ArrayList<Note> notes = new ArrayList<>();
        String[] measures = notation.split(" \\| ");
        for (int measure = 0; measure < measures.length; measure++) {
            int beat = 0;
            for (String token : measures[measure].split(" ")) {
                int midi = 60 + "C D EF G A B".indexOf(token.charAt(0));
                int finger = token.charAt(1) - '0';
                int beats = token.length() > 2 ? Integer.parseInt(token.substring(3)) : 1;
                if (midi < 60 || finger < 1 || finger > 5 || beats < 1) {
                    throw new IllegalArgumentException(token);
                }
                notes.add(new Note(midi, finger, beats, measure, beat));
                beat += beats;
            }
            if (beat != meter) throw new IllegalArgumentException(title + " " + (measure + 1));
        }
        return new Song(title, description, meter, tempo, notes.toArray(new Note[0]));
    }

    static String name(int midi) {
        return NAMES[midi % 12] + (midi / 12 - 1);
    }

    static boolean isBlack(int midi) {
        return NAMES[midi % 12].endsWith("♯");
    }

    static int staffStep(int midi) {
        return (midi / 12 - 5) * 7 + STAFF_STEPS[midi % 12];
    }
}

