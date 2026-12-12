package com.qinjian.piano;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.content.res.ColorStateList;
import android.graphics.Typeface;
import android.graphics.Insets;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Space;
import android.widget.TextView;

public final class MainActivity extends Activity {
    private static final int MICROPHONE_REQUEST = 17;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Practice practice = new Practice(Music.SONGS[0]);
    private final Microphone microphone = new Microphone();
    private final int[] scores = new int[Music.SONGS.length];
    private PianoSound sound;
    private TextView status;
    private TextView subtitle;
    private TextView sheetHeader;
    private TextView progress;
    private TextView noteLabel;
    private TextView fingerLabel;
    private TextView modeButton;
    private TextView followButton;
    private TextView rewindButton;
    private TextView nextButton;
    private TextView sensorButton;
    private SignalMeterView signalMeter;
    private LinearLayout microphoneMeterRow;
    private TextView[] songButtons;
    private StaffView staff;
    private KeyboardView keyboard;
    private HandView hand;
    private LinearLayout root;
    private LinearLayout songs;
    private int songIndex;
    private int mode;
    private boolean follow;
    private int observed = -1;
    private int preview = -1;
    private int feedbackColor = Palette.MUTED;
    private long microphoneStartedAt;
    private long lastDetectedNoteAt;
    private long lastSignalStatusAt;
    private String feedback = "";
    private int lastScoredPosition = -1;

    private int dp(float value) { return Palette.dp(this, value); }

    @Override public void onCreate(Bundle saved) {
        super.onCreate(saved);
        Window window = getWindow();
        window.setStatusBarColor(Palette.PAPER);
        window.setNavigationBarColor(Palette.PAPER);
        window.getDecorView().setSystemUiVisibility(
            View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        sound = new PianoSound(this);
        createScreen();
    }

    private void createScreen() {
        root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Palette.PAPER);
        TextView heading = text("琴间", 26, Palette.INK, true);
        heading.setLetterSpacing(.025f);
        root.addView(heading, new LinearLayout.LayoutParams(-1, dp(55)));
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        root.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));
        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(dp(17), dp(3), dp(17), dp(17));
        scroll.addView(content);
        createSongs(content);

        LinearLayout card = column(Palette.CREAM, 21, Palette.LINE);
        card.setPadding(dp(15), dp(15), dp(15), dp(14));
        content.addView(card, margins(-1, -2, 0, 0, 0, 0));

        LinearLayout controls = row();
        TextView modeLabel = text("学习模式", 12, Palette.MUTED, false);
        controls.addView(modeLabel, center(-2, -2));
        modeButton = button("跟弹", Palette.FOREST);
        controls.addView(modeButton, margins(-2, dp(36), 9, 0, 0, 0));
        modeButton.setOnClickListener(view -> setMode(mode == 0 ? 1 : 0));
        followButton = button("自动翻谱", Palette.MINT);
        followButton.setTextColor(Palette.FOREST);
        controls.addView(followButton, margins(-2, dp(36), 0, 0, 0, 0));
        followButton.setOnClickListener(view -> setFollow(!follow));
        card.addView(controls);

        sheetHeader = text("", 11, Palette.MUTED, false);
        card.addView(sheetHeader, margins(-2, -2, 2, 12, 0, 1));

        status = text("", 15, Palette.INK, true);
        card.addView(status, margins(-2, -2, 1, 1, 0, 0));

        microphoneMeterRow = row();
        microphoneMeterRow.setVisibility(View.GONE);
        TextView signalLabel = text("输入音量", 11, Palette.MUTED, false);
        microphoneMeterRow.addView(signalLabel, margins(dp(68), -2, 0, 0, 9, 0));
        signalMeter = new SignalMeterView(this);
        microphoneMeterRow.addView(signalMeter, new LinearLayout.LayoutParams(0, dp(26), 1));
        card.addView(microphoneMeterRow, margins(-1, dp(30), 0, 2, 0, 5));

        staff = new StaffView(this, practice, this::seek);
        card.addView(staff, margins(-1, dp(172), -1, 2, -1, 0));

        LinearLayout keyHeading = row();
        noteLabel = text("", 14, Palette.INK, true);
        keyHeading.addView(noteLabel, new LinearLayout.LayoutParams(0, dp(27), 1));
        progress = text("", 12, Palette.MUTED, false);
        keyHeading.addView(progress, center(-2, -1));
        card.addView(keyHeading, margins(-2, -2, 0, 1, 0, 0));

        keyboard = new KeyboardView(this, sound, this::playNote);
        keyboard.setContentDescription("C4 到 B4，一个八度钢琴键盘，可按住或多指弹奏");
        card.addView(keyboard, margins(-1, dp(164), -1, 0, -1, 0));

        TextView noteHint = text("谱面上点任一音符，可跳转预览指法", 11, Palette.MUTED, false);
        card.addView(noteHint, center(-2, dp(25)));

        LinearLayout fingers = row();
        hand = new HandView(this);
        fingers.addView(hand, margins(dp(104), dp(122), -1, 0, 0, 0));
        LinearLayout detail = column(0, 0, 0);
        detail.setGravity(Gravity.CENTER_VERTICAL);
        fingerLabel = text("", 18, Palette.INK, true);
        detail.addView(fingerLabel, margins(-2, -2, 0, 0, 0, 1));
        TextView hint = text("右手五指分配 · 指尖显示轻触动作", 11, Palette.MUTED, false);
        detail.addView(hint, margins(-2, -2, 5, 6, 0, 0));
        fingers.addView(detail, new LinearLayout.LayoutParams(0, -1, 1));
        card.addView(fingers, margins(-1, dp(128), 0, 0, 0, 0));

        LinearLayout actions = row();
        rewindButton = button("重来", Palette.MINT);
        rewindButton.setTextColor(Palette.FOREST);
        actions.addView(rewindButton, new LinearLayout.LayoutParams(0, dp(42), 1));
        rewindButton.setOnClickListener(view -> seek(0));
        sensorButton = button("检测真琴", Palette.FOREST);
        actions.addView(sensorButton, margins(0, dp(42), 9, 0, 0, 0));
        sensorButton.setLayoutParams(new LinearLayout.LayoutParams(0, dp(42), 2));
        sensorButton.setOnClickListener(view -> requestMicrophone());
        nextButton = button("下一曲 →", Palette.GREEN);
        actions.addView(nextButton, margins(0, dp(42), 9, 0, 0, 0));
        nextButton.setLayoutParams(new LinearLayout.LayoutParams(0, dp(42), 2));
        nextButton.setOnClickListener(view -> selectSong((songIndex + 1) % Music.SONGS.length));
        card.addView(actions, margins(-1, -2, 0, 0, 0, 1));
        setContentView(root);
        root.setOnApplyWindowInsetsListener((view, insets) -> {
            int top;
            int bottom;
            if (Build.VERSION.SDK_INT >= 30) {
                Insets systemBars = insets.getInsets(WindowInsets.Type.systemBars());
                top = systemBars.top;
                bottom = systemBars.bottom;
            } else {
                top = insets.getSystemWindowInsetTop();
                bottom = insets.getSystemWindowInsetBottom();
            }
            view.setPadding(view.getPaddingLeft(), top, view.getPaddingRight(), bottom);
            return insets;
        });
        root.requestApplyInsets();
        refresh();
    }

    private void createSongs(LinearLayout content) {
        songs = row();
        content.addView(songs, margins(-1, dp(40), 0, 0, 0, 11));
        songButtons = new TextView[Music.SONGS.length];
        for (int i = 0; i < Music.SONGS.length; i++) {
            final int index = i;
            TextView choice = button(Music.SONGS[i].title(), Palette.CREAM);
            choice.setTextColor(Palette.MUTED);
            choice.setTextSize(11);
            songButtons[i] = choice;
            LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(0, dp(40), 1);
            if (i > 0) params.leftMargin = dp(6);
            songs.addView(choice, params);
            choice.setOnClickListener(view -> selectSong(index));
        }
    }

    private LinearLayout row() {
        LinearLayout result = new LinearLayout(this);
        result.setOrientation(LinearLayout.HORIZONTAL);
        result.setGravity(Gravity.CENTER_VERTICAL);
        return result;
    }

    private LinearLayout column(int color, float radius, int stroke) {
        LinearLayout result = new LinearLayout(this);
        result.setOrientation(LinearLayout.VERTICAL);
        result.setBackground(Palette.shape(this, color, radius, stroke));
        return result;
    }

    private TextView text(String value, int size, int color, boolean bold) {
        TextView result = new TextView(this);
        result.setText(value);
        result.setTextSize(size);
        result.setTextColor(color);
        if (bold) result.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        result.setGravity(Gravity.CENTER_VERTICAL);
        return result;
    }

    private TextView button(String label, int background) {
        TextView result = text(label, 12, Palette.CREAM, true);
        result.setGravity(Gravity.CENTER);
        result.setBackground(Palette.shape(this, background, 12, 0));
        result.setMinWidth(dp(53));
        result.setPadding(dp(10), 0, dp(10), 0);
        result.setClickable(true);
        result.setFocusable(true);
        return result;
    }

    private LinearLayout.LayoutParams margins(int width, int height, int left, int top, int right, int bottom) {
        LinearLayout.LayoutParams result = new LinearLayout.LayoutParams(width, height);
        result.setMargins(left < 0 ? 0 : dp(left), top < 0 ? 0 : dp(top),
            right < 0 ? 0 : dp(right), bottom < 0 ? 0 : dp(bottom));
        return result;
    }

    private LinearLayout.LayoutParams center(int width, int height) {
        LinearLayout.LayoutParams result = new LinearLayout.LayoutParams(width, height);
        result.gravity = Gravity.CENTER_VERTICAL;
        return result;
    }

    private void selectSong(int index) {
        stopMicrophone(false);
        songIndex = index;
        practice.select(Music.SONGS[index]);
        observed = -1;
        preview = -1;
        feedback = "";
        lastScoredPosition = -1;
        refresh();
    }

    private void seek(int index) {
        practice.seek(index);
        observed = -1;
        preview = -1;
        feedback = "已跳到第 " + (index + 1) + " 个音符";
        feedbackColor = Palette.MUTED;
        lastScoredPosition = -1;
        refresh();
    }

    private void playNote(int midi) {
        if (mode == 0) practiceResult(midi);
        else {
            preview = midi;
            feedback = "已试听 " + Music.name(midi) + "，按谱面继续";
            feedbackColor = Palette.MUTED;
            refresh();
        }
    }

    private void practiceResult(int midi) {
        lastDetectedNoteAt = SystemClock.uptimeMillis();
        Music.Note intended = practice.current();
        observed = midi;
        if (midi != intended.midi()) {
            feedback = "听到 " + Music.name(midi) + "，谱面是 " + Music.name(intended.midi()) + "，请重弹";
            feedbackColor = Palette.RED;
            refresh();
            return;
        }
        if (lastScoredPosition != practice.cursor()) {
            scores[songIndex]++;
            lastScoredPosition = practice.cursor();
        }
        Practice.Result result = practice.play(midi);
        feedbackColor = Palette.GREEN;
        if (result == Practice.Result.COMPLETE) feedback = "太好了！本曲已完成";
        else feedback = "正确 ✓    " + Music.name(midi) + "    下一音 " + Music.name(practice.current().midi());
        refresh();
        if (result == Practice.Result.COMPLETE) main.postDelayed(this::advanceSong, 1200);
    }

    private void advanceSong() {
        if (!practice.complete()) return;
        selectSong((songIndex + 1) % Music.SONGS.length);
    }

    private void setMode(int next) {
        mode = next;
        if (mode == 0) stopMicrophone(false);
        preview = -1;
        feedback = mode == 0 ? "跟弹模式：听谱后在屏幕上弹奏" : "指法模式：试听琴键并查看建议指法";
        feedbackColor = Palette.MUTED;
        refresh();
    }

    private void setFollow(boolean enabled) {
        follow = enabled;
        staff.setFollow(enabled);
        feedback = enabled ? "自动翻谱已开启" : "自动翻谱已关闭";
        feedbackColor = Palette.MUTED;
        refresh();
    }

    private void requestMicrophone() {
        if (mode != 0) setMode(0);
        if (microphoneActive()) {
            stopMicrophone(false);
            return;
        }
        if (Build.VERSION.SDK_INT >= 23
            && checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, MICROPHONE_REQUEST);
            return;
        }
        startMicrophone();
    }

    private void startMicrophone() {
        if (!microphone.start(new Microphone.Listener() {
            @Override public void onInputLevel(double rms) { updateMicrophoneFeedback(rms); }
            @Override public void onNote(int midi) { practiceResult(midi); }
            @Override public void onError() {
                sensorButton.setText("检测真琴");
                sensorButton.setEnabled(true);
                keyboard.setTouchEnabled(true);
                microphoneMeterRow.setVisibility(View.GONE);
                feedback = "麦克风监听已停止，请重新开始";
                feedbackColor = Palette.RED;
                refresh();
            }
        })) {
            feedback = "麦克风暂不可用，请检查系统录音权限";
            feedbackColor = Palette.RED;
            refresh();
            return;
        }
        keyboard.setTouchEnabled(false);
        sensorButton.setText("停止检测");
        microphoneStartedAt = SystemClock.uptimeMillis();
        lastDetectedNoteAt = 0;
        lastSignalStatusAt = 0;
        microphoneMeterRow.setVisibility(View.VISIBLE);
        signalMeter.setRms(0);
        feedback = "麦克风已开启 · 请弹一个单独的琴键";
        feedbackColor = Palette.GREEN;
        refresh();
    }

    private boolean microphoneActive() {
        return sensorButton != null && sensorButton.getText().toString().equals("停止检测");
    }

    private void updateMicrophoneFeedback(double rms) {
        if (!microphoneActive()) return;
        signalMeter.setRms(rms);
        long now = SystemClock.uptimeMillis();
        if (now - lastDetectedNoteAt < 1200 || now - lastSignalStatusAt < 350) return;
        lastSignalStatusAt = now;
        long listeningFor = now - microphoneStartedAt;
        if (rms < 90) {
            feedback = "麦克风正在监听 · 尚未听到明显声音";
            feedbackColor = Palette.MUTED;
        } else if (rms < 220) {
            feedback = "手机收到较轻的声音 · 请靠近钢琴，单独弹一个键";
            feedbackColor = Palette.MUTED;
        } else if (listeningFor > 1800) {
            feedback = "手机已收到声音，但未识别出音高 · 请单独、慢一点弹一个键";
            feedbackColor = 0xffa36618;
        } else {
            feedback = "已收到声音 · 正在识别音高";
            feedbackColor = Palette.GREEN;
        }
        status.setText(feedback);
        status.setTextColor(feedbackColor);
    }

    private void stopMicrophone(boolean update) {
        microphone.stop();
        if (keyboard != null) keyboard.setTouchEnabled(true);
        if (sensorButton != null) sensorButton.setText("检测真琴");
        if (microphoneMeterRow != null) microphoneMeterRow.setVisibility(View.GONE);
        if (update) refresh();
    }

    @Override public void onRequestPermissionsResult(int request, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(request, permissions, results);
        if (request == MICROPHONE_REQUEST) {
            if (results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) startMicrophone();
            else {
                feedback = "已拒绝麦克风权限。跟弹和看谱仍可使用";
                feedbackColor = Palette.RED;
                refresh();
            }
        }
    }

    private void refresh() {
        if (root == null || staff == null) return;
        Music.Song song = practice.song();
        Music.Note current = practice.current();
        Music.Note shown = preview >= 0 ? new Music.Note(preview, 1, 1, 0, 0) : current;
        staff.setFollow(follow);
        staff.setScoreDescription();
        sheetHeader.setText(song.description() + "     ♩  " + song.tempo()
            + " BPM     ·     " + (practice.current().measure() + 1) + " / "
            + (song.notes()[song.notes().length - 1].measure() + 1) + " 小节");
        if (practice.complete()) sheetHeader.setText(song.description() + "     全曲完成 ✓");
        noteLabel.setText(preview >= 0 ? "琴键试听" : "第 " + (practice.cursor() + 1) + " 个音符    ·    " + Music.name(shown.midi()));
        progress.setText(String.format(java.util.Locale.CHINA, "已弹 %02d · 共 %02d  音",
            scores[songIndex], song.notes().length));
        String fallback = mode == 0 ? "跟弹模式：照谱按键，答对后自动进入下一音"
            : "指法模式：在琴键试听，并观察右手姿势";
        String message = feedback.isEmpty() ? fallback : feedback;
        status.setText(message);
        status.setTextColor(feedback.isEmpty() ? Palette.INK : feedbackColor);
        staff.setScoreDescription();
        staff.invalidate();
        keyboard.show(current.midi(), observed, preview);
        hand.setFinger(shown.finger());
        fingerLabel.setText("右手 · " + shown.finger() + " 指    " + Music.FINGERS[shown.finger() - 1]);
        for (int i = 0; i < songButtons.length; i++) {
            int active = i == songIndex ? Palette.FOREST : Palette.CREAM;
            songButtons[i].setBackground(Palette.shape(this, active, 11, i == songIndex ? 0 : Palette.LINE));
            songButtons[i].setTextColor(i == songIndex ? Palette.CREAM : Palette.MUTED);
        }
        boolean running = microphoneActive();
        modeButton.setText(mode == 0 ? "跟弹" : "看指法");
        modeButton.setBackground(Palette.shape(this, Palette.FOREST, 10, 0));
        followButton.setText(follow ? "翻谱已开" : "自动翻谱");
        sensorButton.setText(running ? "停止检测" : "检测真琴");
    }

    @Override protected void onPause() {
        stopMicrophone(false);
        if (sound != null) sound.pause();
        super.onPause();
    }

    @Override protected void onDestroy() {
        stopMicrophone(false);
        main.removeCallbacksAndMessages(null);
        if (sound != null) sound.close();
        super.onDestroy();
    }
}

