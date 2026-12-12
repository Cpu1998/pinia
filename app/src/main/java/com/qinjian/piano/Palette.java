package com.qinjian.piano;

import android.content.Context;
import android.graphics.drawable.GradientDrawable;

final class Palette {
    static final int PAPER = 0xfff5f3eb;
    static final int CREAM = 0xfffffdf6;
    static final int INK = 0xff182d27;
    static final int MUTED = 0xff51665e;
    static final int LINE = 0xffdcded1;
    static final int GREEN = 0xff17664f;
    static final int FOREST = 0xff173c32;
    static final int MINT = 0xffdceee3;
    static final int LIGHT = 0xffbbebcf;
    static final int RED = 0xffa63c30;

    private Palette() {}

    static int dp(Context context, float value) {
        return Math.round(value * context.getResources().getDisplayMetrics().density);
    }

    static GradientDrawable shape(Context context, int color, float radius, int stroke) {
        GradientDrawable drawable = new GradientDrawable();
        drawable.setColor(color);
        drawable.setCornerRadius(dp(context, radius));
        if (stroke != 0) drawable.setStroke(dp(context, 1), stroke);
        return drawable;
    }
}

