package com.qinjian.piano;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.view.View;

final class SignalMeterView extends View {
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private double rms;
    private boolean clipping;

    SignalMeterView(Context context) {
        super(context);
        setContentDescription("麦克风输入音量");
    }

    void setRms(double rms) {
        this.rms = rms;
        clipping = rms > 12000;
        float decibels = rms > 0 ? (float) (20 * Math.log10(rms / 32768.0)) : -80;
        float fraction = Math.max(0, Math.min(1, (decibels + 54) / 42));
        setContentDescription("麦克风输入音量 " + Math.round(fraction * 100) + "%");
        invalidate();
    }

    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float gap = Palette.dp(getContext(), 3);
        float count = 12;
        float segmentWidth = (getWidth() - gap * (count - 1)) / count;
        float fraction = rms > 0
            ? (float) Math.max(0, Math.min(1, (20 * Math.log10(rms / 32768.0) + 54) / 42))
            : 0;
        int lit = Math.round(fraction * count);
        float top = getHeight() * .28f;
        float bottom = getHeight() * .72f;
        for (int i = 0; i < count; i++) {
            paint.setColor(i < lit ? (clipping ? Palette.RED : Palette.GREEN) : Palette.LINE);
            float left = i * (segmentWidth + gap);
            canvas.drawRoundRect(left, top, left + segmentWidth, bottom, gap, gap, paint);
        }
    }
}
