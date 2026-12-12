package com.qinjian.piano;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.View;


final class HandView extends View {
    private static final float[] TIP_X = {.136f, .285f, .475f, .681f, .847f};
    private static final float[] TIP_Y = {.465f, .209f, .139f, .181f, .291f};
    private final Bitmap[] poses = new Bitmap[5];
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
    private final RectF bounds = new RectF();
    private int finger = 1;

    HandView(Context context) {
        super(context);
        for (int i = 0; i < poses.length; i++) {
            int resource = context.getResources().getIdentifier(
                "hand_finger_" + (i + 1), "drawable", context.getPackageName());
            poses[i] = resource == 0 ? null : BitmapFactory.decodeResource(context.getResources(), resource);
            if (poses[i] == null) throw new IllegalStateException("Missing hand pose " + (i + 1));
        }
        setFinger(1);
    }

    void setFinger(int number) {
        finger = number;
        setContentDescription("右手 " + number + " 指，" + Music.FINGERS[number - 1]);
        invalidate();
    }

    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float height = Math.min(getHeight(), getWidth() * 296f / 256f);
        float width = height * 256f / 296f;
        float left = (getWidth() - width) / 2;
        float top = (getHeight() - height) / 2;
        bounds.set(left, top, left + width, top + height);
        canvas.drawBitmap(poses[finger - 1], null, bounds, paint);
        float x = left + width * TIP_X[finger - 1];
        float y = top + height * TIP_Y[finger - 1];
        float radius = Palette.dp(getContext(), 7);
        paint.setColor(0x86bbebcf);
        canvas.drawCircle(x, y, radius * 1.65f, paint);
        paint.setColor(Palette.LIGHT);
        canvas.drawCircle(x, y, radius, paint);
        paint.setColor(Palette.FOREST);
        paint.setTextAlign(Paint.Align.CENTER);
        paint.setTextSize(radius * 1.45f);
        canvas.drawText(Integer.toString(finger), x, y - (paint.ascent() + paint.descent()) / 2, paint);
    }
}

