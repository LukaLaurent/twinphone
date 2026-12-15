package com.novafox.twinphone;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Color;
import android.text.Editable;
import android.text.InputType;
import android.text.TextWatcher;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;

@SuppressLint("AppCompatCustomView")
final class Typer extends EditText {
    interface Host {
        void onTyped(int removed, String added);

        void onEnter();
    }

    private final Host host;
    private String sent = "";
    private boolean silent;

    Typer(Context c, Host host) {
        super(c);
        this.host = host;
        setBackground(null);
        setTextColor(Color.TRANSPARENT);
        setTextSize(1);
        setPadding(0, 0, 0, 0);
        setCursorVisible(false);
        setAlpha(0.01f);
        setSingleLine(true);
        setFocusable(false);
        setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        setImeOptions(EditorInfo.IME_ACTION_DONE | EditorInfo.IME_FLAG_NO_EXTRACT_UI | EditorInfo.IME_FLAG_NO_FULLSCREEN | EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING);
        setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        addTextChangedListener(new TextWatcher() {
            @Override
            public void beforeTextChanged(CharSequence s, int start, int count, int after) {
            }

            @Override
            public void onTextChanged(CharSequence s, int start, int before, int count) {
            }

            @Override
            public void afterTextChanged(Editable e) {
                if (!silent) changed(e.toString());
            }
        });
        setOnEditorActionListener((v, action, event) -> {
            host.onEnter();
            reset();
            return true;
        });
    }

    private void changed(String now) {
        int same = 0, max = Math.min(sent.length(), now.length());
        while (same < max && sent.charAt(same) == now.charAt(same)) same++;
        if (same > 0 && Character.isHighSurrogate(sent.charAt(same - 1))) same--;
        String gone = sent.substring(same), added = now.substring(same);
        sent = now;
        host.onTyped(gone.codePointCount(0, gone.length()), added);
    }

    void erased() {
        if (sent.isEmpty()) return;
        int end = sent.offsetByCodePoints(sent.length(), -1);
        replace(sent.substring(0, end));
    }

    void reset() {
        replace("");
    }

    private void replace(String s) {
        silent = true;
        sent = s;
        setText(s);
        setSelection(s.length());
        silent = false;
    }
}
