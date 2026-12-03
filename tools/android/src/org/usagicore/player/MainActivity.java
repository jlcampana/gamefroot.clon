package org.usagicore.player;

// La app de Android de un juego de Usagi: un navegador (WebView) a pantalla
// completa con la versión web del juego dentro (assets/). Ver
// docs/tecnica/exportar.md, "Android".
//
// - Sirve los archivos desde https://appassets.androidplatform.net/ (no
//   desde file://, donde el navegador no deja cargar el .wasm).
// - Arranca sola: se salta el botón "Click to play" de la página (aquí el
//   sonido no necesita esa pulsación).
// - El mando de la consola, a teclas: el navegador de Android no pasa los
//   botones del mando a la página (sin Gamepad API en el WebView), así que se
//   traducen a las teclas que entiende Usagi (cruceta y stick = flechas,
//   A = Z, B = X, X/Y = C, Start = Enter: el menú de pausa).

import android.app.Activity;
import android.os.Bundle;
import android.util.Log;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.webkit.ConsoleMessage;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.io.IOException;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;

public class MainActivity extends Activity {
    private static final String HOST = "appassets.androidplatform.net";
    private static final String URL = "https://" + HOST + "/index.html";
    // El stick cuenta como cruceta a partir de esta inclinación (0..1).
    private static final float DEADZONE = 0.5f;

    // Botón del mando -> tecla.
    private static final Map<Integer, Integer> KEYS = new HashMap<>();
    static {
        KEYS.put(KeyEvent.KEYCODE_BUTTON_A, KeyEvent.KEYCODE_Z);
        KEYS.put(KeyEvent.KEYCODE_BUTTON_B, KeyEvent.KEYCODE_X);
        KEYS.put(KeyEvent.KEYCODE_BUTTON_X, KeyEvent.KEYCODE_C);
        KEYS.put(KeyEvent.KEYCODE_BUTTON_Y, KeyEvent.KEYCODE_C);
        KEYS.put(KeyEvent.KEYCODE_BUTTON_L1, KeyEvent.KEYCODE_Z);
        KEYS.put(KeyEvent.KEYCODE_BUTTON_R1, KeyEvent.KEYCODE_X);
        KEYS.put(KeyEvent.KEYCODE_BUTTON_START, KeyEvent.KEYCODE_ENTER);
        KEYS.put(KeyEvent.KEYCODE_BUTTON_SELECT, KeyEvent.KEYCODE_ESCAPE);
        KEYS.put(KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_Z);
    }

    private WebView web;
    // Dirección que marca ahora el stick o la cruceta analógica (hat): la
    // tecla de flecha pulsada por cada eje, o 0.
    private int axisX = 0, axisY = 0;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        requestWindowFeature(Window.FEATURE_NO_TITLE);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        web = new WebView(this);
        setContentView(web);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        // Los mensajes de la página (print de Lua, errores) van al registro
        // de Android: adb logcat -s usagi
        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onConsoleMessage(ConsoleMessage m) {
                Log.i("usagi", m.message() + " (" + m.sourceId() + ":" + m.lineNumber() + ")");
                return true;
            }
        });
        web.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest req) {
                if (!HOST.equals(req.getUrl().getHost())) return null;
                String path = req.getUrl().getPath();
                if (path == null || path.equals("/")) path = "/index.html";
                try {
                    InputStream in = getAssets().open("web" + path);
                    return new WebResourceResponse(mime(path), null, in);
                } catch (IOException e) {
                    return new WebResourceResponse("text/plain", null, 404, "Not Found", null, null);
                }
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                // Sin el borde de "elemento elegido" del navegador alrededor del
                // juego, y arranca en cuanto el motor está listo (sin "Click to play").
                view.evaluateJavascript(
                    "var st = document.createElement('style');"
                    + "st.textContent = '*:focus { outline: none !important; }';"
                    + "document.head.appendChild(st);"
                    + "(function go(){ if (typeof runtimeReady !== 'undefined' && runtimeReady) start();"
                    + " else setTimeout(go, 100); })();", null);
            }
        });
        web.setFocusable(true);
        web.requestFocus();
        web.loadUrl(URL);
        hideBars();
    }

    private static String mime(String path) {
        if (path.endsWith(".html")) return "text/html";
        if (path.endsWith(".js")) return "application/javascript";
        if (path.endsWith(".wasm")) return "application/wasm";
        return "application/octet-stream";
    }

    // Pantalla completa de verdad: sin barras de estado ni de navegación.
    private void hideBars() {
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController c = getWindow().getInsetsController();
            if (c != null) {
                c.hide(WindowInsets.Type.statusBars() | WindowInsets.Type.navigationBars());
                c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            }
        } else {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        }
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) hideBars();
    }

    // Envía una tecla a la página.
    private void key(int action, int code) {
        web.dispatchKeyEvent(new KeyEvent(action, code));
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
        Integer to = KEYS.get(e.getKeyCode());
        if (to != null) {
            if (e.getRepeatCount() == 0) key(e.getAction(), to);
            return true;
        }
        // Atrás: a Usagi le llega como Escape (no cierra la app de golpe).
        if (e.getKeyCode() == KeyEvent.KEYCODE_BACK) {
            if (e.getRepeatCount() == 0) key(e.getAction(), KeyEvent.KEYCODE_ESCAPE);
            return true;
        }
        return super.dispatchKeyEvent(e);
    }

    // Stick izquierdo y cruceta "analógica" (hat) -> flechas.
    @Override
    public boolean dispatchGenericMotionEvent(MotionEvent e) {
        if ((e.getSource() & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK
                && e.getAction() == MotionEvent.ACTION_MOVE) {
            float x = e.getAxisValue(MotionEvent.AXIS_X);
            float y = e.getAxisValue(MotionEvent.AXIS_Y);
            float hx = e.getAxisValue(MotionEvent.AXIS_HAT_X);
            float hy = e.getAxisValue(MotionEvent.AXIS_HAT_Y);
            if (Math.abs(hx) > Math.abs(x)) x = hx;
            if (Math.abs(hy) > Math.abs(y)) y = hy;
            axisX = axis(axisX, x, KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT);
            axisY = axis(axisY, y, KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN);
            return true;
        }
        return super.dispatchGenericMotionEvent(e);
    }

    // Suelta la flecha de antes y pulsa la nueva si el eje ha cambiado.
    private int axis(int held, float v, int neg, int pos) {
        int now = v < -DEADZONE ? neg : (v > DEADZONE ? pos : 0);
        if (now != held) {
            if (held != 0) key(KeyEvent.ACTION_UP, held);
            if (now != 0) key(KeyEvent.ACTION_DOWN, now);
        }
        return now;
    }

    @Override
    protected void onPause() {
        super.onPause();
        web.onPause();
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.onResume();
        hideBars();
    }
}
