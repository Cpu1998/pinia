package com.qinjian.piano;

final class Practice {
    enum Result { IGNORED, WRONG, RIGHT, COMPLETE }

    private Music.Song song;
    private int cursor;
    private boolean complete;

    Practice(Music.Song initialSong) {
        select(initialSong);
    }

    void select(Music.Song nextSong) {
        song = nextSong;
        seek(0);
    }

    void seek(int position) {
        cursor = Math.max(0, Math.min(song.notes().length, position));
        if (cursor == song.notes().length) cursor--;
        complete = false;
    }

    Result play(int midi) {
        if (complete) return Result.IGNORED;
        if (midi != current().midi()) return Result.WRONG;
        if (cursor + 1 == song.notes().length) {
            complete = true;
            return Result.COMPLETE;
        }
        cursor++;
        return Result.RIGHT;
    }

    Music.Song song() { return song; }
    Music.Note current() { return song.notes()[cursor]; }
    int cursor() { return cursor; }
    boolean complete() { return complete; }
}

