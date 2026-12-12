package com.qinjian.piano;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;

final class KeyboardView extends ViewGroup {
    interface OnKeyPressed { void press(int midi); }

    private static final int FIRST = 60;
    private static final int[] WHITE = {60, 62, 64, 65, 67, 69, 71,
        72, 74, 76, 77, 79, 81, 83};
    private static final int[] BLACK = {61, 63, 66, 68, 70,
        73, 75, 78, 80, 82};
    private static final int[] BOUNDARY = {1, 2, 4, 5, 6};
    private final TextView[] keys = new TextView[24];
    private final RectF[] positions = new RectF[24];
    private final int[] pointerMIDI = new int[32];
    private final int[] held = new int[24];
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final PianoSound sound;
    private final OnKeyPressed keyPress;
    private boolean touchEnabled = true;
    private int target = 60;
    private int observed = -1;
    private int preview = -1;

    KeyboardView(Context context, PianoSound sound, OnKeyPressed keyPress) {
        super(context);
        this.sound = sound;
        this.keyPress = keyPress;
        setWillNotDraw(false);
        for (int pointer = 0; pointer < pointerMIDI.length; pointer++) pointerMIDI[pointer] = -1;
        for (int midi : WHITE) addKey(midi);
        for (int midi : BLACK) addKey(midi);
    }

    private void addKey(int midi) {
        int index = midi - FIRST;
        positions[index] = new RectF();
        TextView key = new TextView(getContext());
        key.setFocusable(true);
        key.setClickable(true);
        key.setContentDescription(Music.name(midi) + " 琴键");
        key.setOnClickListener(view -> strike(midi));
        keys[index] = key;
        addView(key);
    }

    private int dp(float dp) { return Palette.dp(getContext(), dp); }

    void show(int target, int observed, int preview) {
        this.target = target;
        this.observed = observed;
        this.preview = preview;
        invalidate();
    }

    void setTouchEnabled(boolean enabled) {
        touchEnabled = enabled;
        if (!enabled) clearTouches();
        for (TextView key : keys) key.setEnabled(enabled);
    }

    void clearTouches() {
        for (int i = 0; i < pointerMIDI.length; i++) setPointer(i, -1);
    }

    private void strike(int midi) {
        if (!touchEnabled) return;
        sound.play(midi);
        keyPress.press(midi);
        invalidate();
    }

    @Override protected void onMeasure(int widthSpec, int heightSpec) {
        int width = MeasureSpec.getSize(widthSpec);
        int height = MeasureSpec.getSize(heightSpec);
        float unit = width / 14f;
        float blackWidth = unit * .64f;
        for (int i = 0; i < WHITE.length; i++) {
            place(WHITE[i], i * unit, (i + 1) * unit, height);
        }
        for (int i = 0; i < BLACK.length; i++) {
            float center = (i < BOUNDARY.length ? BOUNDARY[i] : BOUNDARY[i - BOUNDARY.length] + 7) * unit;
            place(BLACK[i], center - blackWidth / 2, center + blackWidth / 2, height * .59f);
        }
        setMeasuredDimension(width, height);
    }

    private void place(int midi, float left, float right, float bottom) {
        positions[midi - FIRST].set(left, 0, right, bottom);
        keys[midi - FIRST].measure(MeasureSpec.makeMeasureSpec(Math.round(right - left), MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec(Math.round(bottom), MeasureSpec.EXACTLY));
    }

    @Override protected void onLayout(boolean changed, int left, int top, int right, int bottom) {
        for (int i = 0; i < keys.length; i++) {
            RectF box = positions[i];
            keys[i].layout(Math.round(box.left), 0, Math.round(box.right), Math.round(box.bottom));
        }
    }

    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        canvas.drawColor(Palette.FOREST);
        for (int midi : WHITE) drawKey(canvas, midi, false);
        for (int midi : BLACK) drawKey(canvas, midi, true);
    }

    private void drawKey(Canvas canvas, int midi, boolean black) {
        RectF box = positions[midi - FIRST];
        boolean active = held[midi - FIRST] > 0 || midi == preview;
        int fill = black ? 0xff253f36 : 0xfffffdf6;
        if (midi == target) fill = Palette.LIGHT;
        if (midi == observed && !active) fill = 0xfff3bcae;
        if (active) fill = 0xff67bd97;
        paint.setColor(0xff102a22);
        canvas.drawRoundRect(box.left + dp(1), box.top, box.right - dp(1), box.bottom,
            dp(5), dp(5), paint);
        paint.setColor(fill);
        canvas.drawRoundRect(box.left + dp(1), box.top, box.right - dp(1), box.bottom - dp(5),
            dp(5), dp(5), paint);
        if (!black) {
            paint.setColor(Palette.INK);
            paint.setTextAlign(Paint.Align.CENTER);
            paint.setTextSize(dp(12));
            canvas.drawText(Music.name(midi), box.centerX(), box.bottom - dp(16), paint);
        }
    }

    @Override public boolean onInterceptTouchEvent(MotionEvent event) { return touchEnabled; }

    @Override public boolean onTouchEvent(MotionEvent event) {
        if (!touchEnabled) return false;
        int point = event.getActionIndex();
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
            case MotionEvent.ACTION_POINTER_DOWN:
                getParent().requestDisallowInterceptTouchEvent(true);
                setPointer(event.getPointerId(point), hit(event.getX(point), event.getY(point)));
                break;
            case MotionEvent.ACTION_MOVE:
                for (int i = 0; i < event.getPointerCount(); i++) {
                    setPointer(event.getPointerId(i), hit(event.getX(i), event.getY(i)));
                }
                break;
            case MotionEvent.ACTION_POINTER_UP:
            case MotionEvent.ACTION_UP:
                setPointer(event.getPointerId(point), -1);
                break;
            case MotionEvent.ACTION_CANCEL:
                clearTouches();
                break;
            default:
                break;
        }
        return true;
    }

    private int hit(float x, float y) {
        for (int midi : BLACK) if (positions[midi - FIRST].contains(x, y)) return midi;
        for (int midi : WHITE) if (positions[midi - FIRST].contains(x, y)) return midi;
        return -1;
    }

    private void setPointer(int pointer, int midi) {
        int previous = pointerMIDI[pointer];
        if (previous == midi) return;
        pointerMIDI[pointer] = midi;
        if (previous >= FIRST) held[previous - FIRST]--;
        if (midi >= FIRST && ++held[midi - FIRST] == 1) strike(midi);
        invalidate();
    }
}

