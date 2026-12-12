package com.qinjian.piano;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.view.MotionEvent;
import android.view.View;

final class StaffView extends View {
    interface OnNoteSelected { void select(int index); }

    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path clef = new Path();
    private final RectF oval = new RectF();
    private final Practice practice;
    private final OnNoteSelected selection;
    private float downX;
    private float downY;
    private boolean follow = true;
    private int pinnedFirstMeasure;

    StaffView(Context context, Practice practice, OnNoteSelected selection) {
        super(context);
        this.practice = practice;
        this.selection = selection;
        setClickable(true);
        setScoreDescription();
    }

    private float dp(float value) { return Palette.dp(getContext(), value); }
    private int firstMeasure() {
        return follow ? practice.current().measure() / 2 * 2 : pinnedFirstMeasure;
    }
    private int lastMeasure() {
        Music.Note[] notes = practice.song().notes();
        return Math.min(firstMeasure() + 1, notes[notes.length - 1].measure());
    }
    private float measureWidth() { return (getWidth() - dp(85)) / (lastMeasure() - firstMeasure() + 1); }
    private float noteX(Music.Note note) {
        return dp(67) + measureWidth() * (note.measure() - firstMeasure()
            + (note.beat() + .42f) / practice.song().meter());
    }

    void setScoreDescription() {
        if (!follow && practice.current().measure() / 2 * 2 == pinnedFirstMeasure) pinnedFirstMeasure = firstMeasure();
        if (follow) pinnedFirstMeasure = practice.current().measure() / 2 * 2;
        setContentDescription(practice.song().title() + "，第 " + (firstMeasure() + 1)
            + " 至 " + (lastMeasure() + 1) + " 小节，当前音 " + Music.name(practice.current().midi()));
        invalidate();
    }

    void setFollow(boolean enabled) {
        follow = enabled;
        if (enabled) pinnedFirstMeasure = practice.current().measure() / 2 * 2;
        invalidate();
    }

    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float middle = getHeight() / 2f + dp(3);
        float gap = dp(10);
        float bottom = middle + 2 * gap;
        int first = firstMeasure();
        int last = lastMeasure();
        float start = dp(15);
        float end = getWidth() - dp(18);
        Music.Note[] notes = practice.song().notes();
        float active = noteX(practice.current());
        if (!practice.complete()) {
            paint.setColor(Palette.MINT);
            canvas.drawRoundRect(active - dp(12), middle - dp(39), active + dp(12),
                bottom + dp(24), dp(9), dp(9), paint);
        }
        for (int i = -2; i <= 2; i++) {
            line(canvas, start, middle + i * gap, end, middle + i * gap, 1, Palette.MUTED);
        }
        if (last > first) {
            float bar = dp(67) + measureWidth();
            line(canvas, bar, bottom - 4 * gap, bar, bottom, 1, Palette.MUTED);
        }
        line(canvas, end, bottom - 4 * gap, end, bottom, 1, Palette.MUTED);
        if (last == notes[notes.length - 1].measure()) {
            line(canvas, end + dp(4), bottom - 4 * gap, end + dp(4), bottom, 2, Palette.MUTED);
        }
        drawClef(canvas, dp(31), middle);
        if (first == 0) {
            String meter = Integer.toString(practice.song().meter());
            label(canvas, meter, dp(56), middle - dp(3), 17, Palette.INK);
            label(canvas, "4", dp(56), bottom - dp(2), 17, Palette.INK);
        }

        for (int index = 0; index < notes.length; index++) {
            Music.Note note = notes[index];
            if (note.measure() < first || note.measure() > last) continue;
            int step = Music.staffStep(note.midi());
            float x = noteX(note);
            float y = bottom + (2 - step) * gap / 2;
            int color = index == practice.cursor() && !practice.complete() ? Palette.GREEN : Palette.INK;
            if (step == 0) line(canvas, x - dp(9), y, x + dp(9), y, 1, color);
            drawNote(canvas, note.beats(), x, y, color);
            label(canvas, Integer.toString(note.finger()), x, middle - dp(28), 11, color);
        }
    }

    private void drawClef(Canvas canvas, float x, float y) {
        canvas.save();
        canvas.translate(x, y);
        canvas.scale(dp(1), dp(1));
        clef.reset();
        clef.moveTo(2, 8);
        clef.cubicTo(-8, 8, -5, -4, 2, -4);
        clef.cubicTo(13, -4, 12, 15, 0, 16);
        clef.cubicTo(-16, 18, -17, 1, -8, -8);
        clef.cubicTo(1, -18, 10, -23, 5, -34);
        clef.cubicTo(-4, -31, -6, -22, -2, -10);
        clef.lineTo(7, 25);
        clef.cubicTo(10, 36, -4, 39, -6, 31);
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeCap(Paint.Cap.ROUND);
        paint.setStrokeWidth(2.25f);
        paint.setColor(Palette.INK);
        canvas.drawPath(clef, paint);
        paint.setStyle(Paint.Style.FILL);
        canvas.drawCircle(-4, 31, 3.1f, paint);
        canvas.restore();
    }

    private void drawNote(Canvas canvas, int beats, float x, float y, int color) {
        float radius = dp(beats == 4 ? 7 : 6);
        oval.set(x - radius, y - dp(3.6f), x + radius, y + dp(3.6f));
        canvas.save();
        canvas.rotate(-17, x, y);
        paint.setColor(color);
        paint.setStyle(beats > 1 ? Paint.Style.STROKE : Paint.Style.FILL);
        paint.setStrokeWidth(dp(1.5f));
        canvas.drawOval(oval, paint);
        paint.setStyle(Paint.Style.FILL);
        canvas.restore();
        if (beats != 4) line(canvas, x + radius - dp(1), y - dp(1), x + radius - dp(1),
            y - dp(28), 1, color);
    }

    private void line(Canvas canvas, float x1, float y1, float x2, float y2, float width, int color) {
        paint.setColor(color);
        paint.setStrokeWidth(dp(width));
        canvas.drawLine(x1, y1, x2, y2, paint);
    }

    private void label(Canvas canvas, String text, float x, float y, float size, int color) {
        paint.setColor(color);
        paint.setTextSize(dp(size));
        paint.setTextAlign(Paint.Align.CENTER);
        canvas.drawText(text, x, y, paint);
    }

    @Override public boolean onTouchEvent(MotionEvent event) {
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = event.getX();
                downY = event.getY();
                return true;
            case MotionEvent.ACTION_UP:
                if (Math.abs(event.getX() - downX) > dp(18) || Math.abs(event.getY() - downY) > dp(18)) {
                    return true;
                }
                Music.Note[] notes = practice.song().notes();
                int selected = -1;
                float nearest = dp(21);
                for (int i = 0; i < notes.length; i++) {
                    Music.Note note = notes[i];
                    if (note.measure() < firstMeasure() || note.measure() > lastMeasure()) continue;
                    float distance = Math.abs(noteX(note) - event.getX());
                    if (distance < nearest) {
                        nearest = distance;
                        selected = i;
                    }
                }
                if (selected >= 0) {
                    selection.select(selected);
                    performClick();
                }
                return true;
            default:
                return true;
        }
    }

    @Override public boolean performClick() { return super.performClick(); }
}

