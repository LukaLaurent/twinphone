package com.novafox.twinphone;

import android.annotation.SuppressLint;
import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.Rect;
import android.graphics.Region;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import android.widget.GridLayout;
import android.widget.ImageView;

import java.util.Collections;

final class Bubble extends FrameLayout {
    interface Host {
        void onBubble(String action);

        void onBubbleMoved(boolean right, float height);
    }

    private static final int ORANGE = 0xFFF28C28, CHARCOAL = 0xFF20252B;
    private static final String[] ACTIONS = {"keyboard", "back", "home", "recents", "notifications", "menu"};
    private static final int[] ICONS = {R.drawable.ic_keyboard, R.drawable.ic_back, R.drawable.ic_home, R.drawable.ic_recents, R.drawable.ic_notif, R.drawable.ic_menu};
    private static final String[] EN = {"Keyboard", "Back", "Home", "Recent apps", "Notifications", "Menu"};
    private static final String[] FR = {"Clavier", "Retour", "Accueil", "Apps récentes", "Notifications", "Menu"};

    private final Host host;
    private final ImageView ball;
    private final GridLayout panel;
    private final int ballSize, cell, gap, slop;
    private final Runnable fade;
    private boolean right, open, dragging;
    private float height;
    private int keys;
    private float downX, downY, startX, startY;

    @SuppressLint("ClickableViewAccessibility")
    Bubble(Context c, boolean french, boolean right, float height, Host host) {
        super(c);
        this.host = host;
        this.right = right;
        this.height = Math.max(0, Math.min(1, height));
        ballSize = dp(52);
        cell = dp(60);
        gap = dp(8);
        slop = ViewConfiguration.get(c).getScaledTouchSlop();

        panel = new GridLayout(c);
        panel.setColumnCount(3);
        panel.setPadding(gap, gap, gap, gap);
        panel.setBackground(round(CHARCOAL, dp(20)));
        panel.setElevation(dp(8));
        panel.setVisibility(GONE);
        panel.setClickable(true);
        for (int i = 0; i < ACTIONS.length; i++) {
            String action = ACTIONS[i];
            ImageView b = new ImageView(c);
            b.setImageResource(ICONS[i]);
            b.setColorFilter(i == 0 ? ORANGE : Color.WHITE);
            b.setScaleType(ImageView.ScaleType.CENTER);
            b.setContentDescription((french ? FR : EN)[i]);
            b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x40FFFFFF), null, round(Color.WHITE, dp(14))));
            b.setOnClickListener(v -> {
                if (!action.equals("back")) close();
                host.onBubble(action);
            });
            GridLayout.LayoutParams lp = new GridLayout.LayoutParams();
            lp.width = cell;
            lp.height = cell;
            panel.addView(b, lp);
        }
        addView(panel, new LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT, Gravity.TOP | Gravity.LEFT));

        ball = new ImageView(c);
        ball.setImageResource(R.drawable.ic_apps);
        ball.setColorFilter(CHARCOAL);
        ball.setScaleType(ImageView.ScaleType.CENTER);
        ball.setBackground(round(ORANGE, ballSize / 2f));
        ball.setElevation(dp(8));
        ball.setContentDescription(french ? "Actions rapides" : "Quick actions");
        ball.setOnClickListener(v -> toggle());
        ball.setOnTouchListener((v, e) -> onBall(e));
        addView(ball, new LayoutParams(ballSize, ballSize, Gravity.TOP | Gravity.LEFT));
        fade = () -> {
            if (!open && !dragging) ball.animate().alpha(0.5f).setDuration(300).start();
        };
    }

    private int dp(float v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }

    private static GradientDrawable round(int color, float radius) {
        GradientDrawable d = new GradientDrawable();
        d.setColor(color);
        d.setCornerRadius(radius);
        return d;
    }

    boolean isOpen() {
        return open;
    }

    void setKeys(int height) {
        if (keys == height) return;
        keys = height;
        place(true);
    }

    void close() {
        if (!open) return;
        open = false;
        panel.setVisibility(GONE);
        ball.setImageResource(R.drawable.ic_apps);
        wake();
    }

    private void toggle() {
        if (open) {
            close();
            return;
        }
        open = true;
        ball.setImageResource(R.drawable.ic_close);
        wake();
        panel.setVisibility(VISIBLE);
        panel.setAlpha(0);
        panel.animate().alpha(1).setDuration(120).start();
        placePanel(ballY());
    }

    private void wake() {
        removeCallbacks(fade);
        ball.animate().alpha(1).setDuration(100).start();
        postDelayed(fade, 2500);
    }

    private Rect area() {
        Insets cut = Insets.NONE;
        WindowInsets in = getRootWindowInsets();
        if (in != null) cut = in.getInsets(WindowInsets.Type.displayCutout());
        int bottom = Math.max(cut.bottom, keys);
        return new Rect(cut.left + gap, cut.top + gap, getWidth() - cut.right - gap, getHeight() - bottom - gap);
    }

    private float ballX() {
        Rect a = area();
        return right ? a.right - ballSize : a.left;
    }

    private float ballY() {
        Rect a = area();
        float full = getHeight() - gap - ballSize - a.top;
        return Math.max(a.top, Math.min(a.bottom - ballSize, a.top + full * height));
    }

    private void place(boolean smooth) {
        if (getWidth() == 0 || dragging) return;
        float x = ballX(), y = ballY();
        ball.animate().cancel();
        if (smooth) ball.animate().x(x).y(y).alpha(1).setDuration(160).start();
        else {
            ball.setX(x);
            ball.setY(y);
        }
        removeCallbacks(fade);
        postDelayed(fade, 2500);
        if (open) placePanel(y);
    }

    private void placePanel(float y) {
        Rect a = area();
        int w = cell * 3 + gap * 2, h = cell * 2 + gap * 2;
        panel.setX(right ? ballX() - gap - w : ballX() + ballSize + gap);
        panel.setY(Math.max(a.top, Math.min(a.bottom - h, y + ballSize / 2f - h / 2f)));
    }

    @Override
    protected void onLayout(boolean changed, int l, int t, int r, int b) {
        super.onLayout(changed, l, t, r, b);
        ball.setSystemGestureExclusionRects(Collections.singletonList(new Rect(0, 0, ballSize, ballSize)));
        if (changed) post(() -> place(false));
    }

    @Override
    public boolean gatherTransparentRegion(Region region) {
        if (region != null) region.setEmpty();
        return false;
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        if (!open) return false;
        if (e.getActionMasked() == MotionEvent.ACTION_UP) close();
        return true;
    }

    private boolean onBall(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = e.getRawX();
                downY = e.getRawY();
                ball.animate().cancel();
                startX = ball.getX();
                startY = ball.getY();
                wake();
                return true;
            case MotionEvent.ACTION_MOVE:
                float dx = e.getRawX() - downX, dy = e.getRawY() - downY;
                if (!dragging && Math.hypot(dx, dy) > slop) {
                    close();
                    dragging = true;
                }
                if (dragging) {
                    Rect a = area();
                    ball.setX(Math.max(a.left, Math.min(a.right - ballSize, startX + dx)));
                    ball.setY(Math.max(a.top, Math.min(a.bottom - ballSize, startY + dy)));
                }
                return true;
            case MotionEvent.ACTION_UP:
                if (dragging) drop();
                else ball.performClick();
                return true;
            case MotionEvent.ACTION_CANCEL:
                if (dragging) drop();
                return true;
        }
        return true;
    }

    private void drop() {
        dragging = false;
        Rect a = area();
        right = ball.getX() + ballSize / 2f > (a.left + a.right) / 2f;
        float full = getHeight() - gap - ballSize - a.top;
        height = full <= 0 ? 0 : Math.max(0, Math.min(1, (ball.getY() - a.top) / full));
        place(true);
        host.onBubbleMoved(right, height);
    }
}
