package com.example.piliplus;

import android.annotation.SuppressLint;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.res.Resources;
import android.graphics.PixelFormat;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.MotionEvent;
import android.view.TextureView;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.ImageView;
import android.widget.ProgressBar;
import android.widget.TextView;

import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.datasource.DefaultHttpDataSource;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.source.MediaSource;
import androidx.media3.exoplayer.source.MergingMediaSource;
import androidx.media3.exoplayer.source.ProgressiveMediaSource;

import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletionService;
import java.util.concurrent.ExecutorCompletionService;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

/**
 * 系统级悬浮窗小窗播放：窗口、播放器、手势都在这里，Service 只负责保活。
 *
 * 2.2.1.43 修正：B 站 playurl 的候选地址里，前排常是 os=mcdn 的 PCDN 节点，
 * 实测 404；直接换 host 到镜像又会 403（签名绑 host）。所以这里接收全部候选，
 * 并发探测后取第一个 200/206 的地址；播放报错还会自动顺延到下一个候选。
 */
public final class MiniWindowManager implements Player.Listener {
    private static final String TAG = "MiniWindow";
    private static final String PREFS = "mini_window";
    private static final String KEY_X = "x";
    private static final String KEY_Y = "y";
    private static final String UA =
            "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) "
                    + "Chrome/120.0.0.0 Mobile Safari/537.36";
    private static final String REFERER = "https://www.bilibili.com";

    private static MiniWindowManager sInstance;

    public static MiniWindowManager get() {
        if (sInstance == null) {
            sInstance = new MiniWindowManager();
        }
        return sInstance;
    }

    private final Handler main = new Handler(Looper.getMainLooper());

    private Context appCtx;
    private WindowManager wm;
    private View root;
    private WindowManager.LayoutParams lp;
    private TextureView texture;
    private ImageView btnPlay;
    private ProgressBar loading;
    private ExoPlayer player;
    private boolean showing;
    /** 每次 show/hide 递增，用于作废上一次 show 遗留的后台探测回调 */
    private int generation = 0;

    private String bvid;
    private long cid;
    private int videoW = 16;
    private int videoH = 9;
    private int winW;
    private int winH;

    private final List<String> videoCands = new ArrayList<>();
    private final List<String> audioCands = new ArrayList<>();
    private int candIdx;
    private int retryCount;
    private long startPosMs;
    /** 探测出来的音频地址，换视频候选时沿用同一个 */
    private String resolvedAudio;

    private float downRawX;
    private float downRawY;
    private int downLpX;
    private int downLpY;
    private boolean moved;

    private MiniWindowManager() {
    }

    public boolean isShowing() {
        return showing;
    }

    public boolean isPlaying() {
        return player != null && player.isPlaying();
    }

    @SuppressLint("ClickableViewAccessibility")
    public void show(Context ctx, List<String> videoUrls, List<String> audioUrls, String title,
                     String sBvid, long sCid, long posMs, int vw, int vh) {
        if (ctx == null || videoUrls == null || videoUrls.isEmpty()) {
            return;
        }
        if (showing) {
            hide();
        }
        final int gen = ++generation;
        resolvedAudio = null;
        appCtx = ctx.getApplicationContext();
        bvid = sBvid;
        cid = sCid;
        startPosMs = posMs;
        videoW = vw > 0 ? vw : 16;
        videoH = vh > 0 ? vh : 9;
        candIdx = 0;
        retryCount = 0;
        videoCands.clear();
        videoCands.addAll(videoUrls);
        audioCands.clear();
        if (audioUrls != null) {
            audioCands.addAll(audioUrls);
        }

        wm = (WindowManager) appCtx.getSystemService(Context.WINDOW_SERVICE);
        if (wm == null) {
            return;
        }

        root = LayoutInflater.from(appCtx).inflate(R.layout.mini_window, null);
        Resources res = appCtx.getResources();
        int screenW = res.getDisplayMetrics().widthPixels;
        int screenH = res.getDisplayMetrics().heightPixels;
        winW = Math.min(dp(310), Math.max(dp(200), (int) (screenW * 0.62f)));
        int videoHpx = (int) (winW * (float) videoH / (float) videoW);
        // 竖屏视频别让窗口串出屏幕
        int maxVideoH = (int) (screenH * 0.58f);
        if (videoHpx > maxVideoH) {
            videoHpx = maxVideoH;
        }
        winH = videoHpx + dp(52);

        View box = root.findViewById(R.id.mini_video_box);
        ViewGroup.LayoutParams boxLp = box.getLayoutParams();
        boxLp.height = videoHpx;
        box.setLayoutParams(boxLp);

        texture = root.findViewById(R.id.mini_texture);
        btnPlay = root.findViewById(R.id.mini_play);
        loading = root.findViewById(R.id.mini_loading);

        TextView tvTitle = root.findViewById(R.id.mini_title);
        TextView tvLabel = root.findViewById(R.id.mini_label);
        tvTitle.setText(title == null ? "" : title);
        tvLabel.setText("接下来播放");

        int windowType = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                : WindowManager.LayoutParams.TYPE_PHONE;
        lp = new WindowManager.LayoutParams(
                winW,
                winH,
                windowType,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                        // TextureView 只能在硬件加速窗口里渲染，不加这个标志窗口走软件绘制，
                        // TextureView 会“什么都不画” —— 43 版没画面就是这个原因
                        | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.TOP | Gravity.START;

        SharedPreferences sp = appCtx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        int sx = sp.getInt(KEY_X, -1);
        int sy = sp.getInt(KEY_Y, -1);
        if (sx < 0 || sx > screenW - winW) {
            sx = screenW - winW - dp(12);
        }
        if (sy < 0 || sy > screenH - winH) {
            sy = screenH - winH - dp(140);
        }
        lp.x = sx;
        lp.y = sy;

        try {
            wm.addView(root, lp);
            showing = true;
        } catch (Exception e) {
            Log.e(TAG, "addView failed", e);
            root = null;
            return;
        }

        root.findViewById(R.id.mini_close).setOnClickListener(v -> MiniWindowService.stop(appCtx));
        btnPlay.setOnClickListener(v -> togglePlay());
        // 整窗可拖（子控件先消费点击，不影响播放/关闭）
        root.setOnTouchListener(this::onTouch);

        if (loading != null) {
            loading.setVisibility(View.VISIBLE);
        }

        // 探测候选地址要发网络请求，放后台线程；挑好再回主线程建播放器
        final List<String> vList = new ArrayList<>(videoCands);
        final List<String> aList = new ArrayList<>(audioCands);
        new Thread(() -> {
            String v = pickPlayable(vList, "video");
            String a = aList.isEmpty() ? null : pickPlayable(aList, "audio");
            main.post(() -> {
                if (!showing || generation != gen || root == null) {
                    return;
                }
                startPlay(v, a);
            });
        }, "mini-window-probe").start();
    }

    /** 主线程：用探测出来的地址起播放器 */
    private void startPlay(String videoUrl, String audioUrl) {
        if (!showing || root == null || videoUrl == null) {
            if (loading != null) {
                loading.setVisibility(View.GONE);
            }
            return;
        }
        if (audioUrl != null && !audioUrl.isEmpty()) {
            resolvedAudio = audioUrl;
        }
        if (player != null) {
            try {
                player.removeListener(this);
            } catch (Exception ignored) {
            }
            try {
                player.release();
            } catch (Exception ignored) {
            }
        }
        player = new ExoPlayer.Builder(appCtx).build();
        player.setVideoTextureView(texture);
        player.addListener(this);

        Map<String, String> headers = new HashMap<>();
        headers.put("Referer", REFERER);
        MediaSource videoSource = buildSource(videoUrl, headers);
        MediaSource src;
        if (audioUrl != null && !audioUrl.isEmpty()) {
            src = new MergingMediaSource(videoSource, buildSource(audioUrl, headers));
        } else {
            src = videoSource;
        }
        player.setMediaSource(src, Math.max(0L, startPosMs));
        player.prepare();
        player.play();
        updatePlayIcon(true);
    }

    /**
     * 并发探测候选地址，取第一个返回 200/206 的。
     * 全部探测不出来就退回第一个，交给播放器自己报错。
     */
    private String pickPlayable(List<String> urls, String tag) {
        if (urls == null || urls.isEmpty()) {
            return null;
        }
        if (urls.size() == 1) {
            return urls.get(0);
        }
        ExecutorService pool = Executors.newFixedThreadPool(Math.min(urls.size(), 4));
        CompletionService<String> ecs = new ExecutorCompletionService<>(pool);
        for (final String u : urls) {
            ecs.submit(() -> probeReachable(u) ? u : null);
        }
        String hit = null;
        long deadline = System.currentTimeMillis() + 6000L;
        for (int i = 0; i < urls.size() && hit == null; i++) {
            long wait = deadline - System.currentTimeMillis();
            if (wait <= 0) {
                break;
            }
            try {
                Future<String> f = ecs.poll(wait, TimeUnit.MILLISECONDS);
                if (f == null) {
                    break;
                }
                hit = f.get();
            } catch (Exception ignored) {
            }
        }
        pool.shutdownNow();
        if (hit != null) {
            Log.i(TAG, tag + " 可用: " + hostOf(hit));
            return hit;
        }
        Log.w(TAG, tag + " 全部探测失败，回退第一候选: " + hostOf(urls.get(0)));
        return urls.get(0);
    }

    private boolean probeReachable(String url) {
        HttpURLConnection conn = null;
        try {
            conn = (HttpURLConnection) new URL(url).openConnection();
            conn.setInstanceFollowRedirects(true);
            conn.setConnectTimeout(3500);
            conn.setReadTimeout(3500);
            conn.setRequestProperty("Range", "bytes=0-1");
            conn.setRequestProperty("Referer", REFERER);
            conn.setRequestProperty("User-Agent", UA);
            int code = conn.getResponseCode();
            if (code == 200 || code == 206) {
                return true;
            }
            Log.w(TAG, "探测 " + code + " " + hostOf(url));
        } catch (Exception e) {
            Log.w(TAG, "探测异常 " + hostOf(url) + " " + e.getClass().getSimpleName());
        } finally {
            if (conn != null) {
                conn.disconnect();
            }
        }
        return false;
    }

    private static String hostOf(String url) {
        try {
            return new URL(url).getHost();
        } catch (Exception e) {
            return "?";
        }
    }

    private MediaSource buildSource(String url, Map<String, String> headers) {
        DefaultHttpDataSource.Factory factory = new DefaultHttpDataSource.Factory()
                .setUserAgent(UA)
                .setDefaultRequestProperties(headers)
                .setConnectTimeoutMs(15000)
                .setReadTimeoutMs(15000)
                .setAllowCrossProtocolRedirects(true);
        return new ProgressiveMediaSource.Factory(factory)
                .createMediaSource(MediaItem.fromUri(url));
    }

    private boolean onTouch(View v, MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downRawX = e.getRawX();
                downRawY = e.getRawY();
                downLpX = lp.x;
                downLpY = lp.y;
                moved = false;
                return true;
            case MotionEvent.ACTION_MOVE:
                int dx = (int) (e.getRawX() - downRawX);
                int dy = (int) (e.getRawY() - downRawY);
                if (!moved && (Math.abs(dx) > dp(5) || Math.abs(dy) > dp(5))) {
                    moved = true;
                }
                if (moved) {
                    lp.x = downLpX + dx;
                    lp.y = downLpY + dy;
                    clampPosition();
                    try {
                        wm.updateViewLayout(root, lp);
                    } catch (Exception ignored) {
                    }
                }
                return true;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                if (!moved) {
                    openApp();
                } else {
                    snapToEdge();
                    savePosition();
                }
                return true;
            default:
                return false;
        }
    }

    private void clampPosition() {
        Resources res = appCtx.getResources();
        int screenW = res.getDisplayMetrics().widthPixels;
        int screenH = res.getDisplayMetrics().heightPixels;
        lp.x = Math.max(0, Math.min(lp.x, screenW - winW));
        lp.y = Math.max(0, Math.min(lp.y, screenH - winH));
    }

    /** 松手吸附到较近的一侧边缘，和 B 站小窗一致 */
    private void snapToEdge() {
        if (appCtx == null || wm == null || root == null) {
            return;
        }
        int screenW = appCtx.getResources().getDisplayMetrics().widthPixels;
        int leftGap = lp.x;
        int rightGap = screenW - lp.x - winW;
        lp.x = leftGap <= rightGap ? dp(8) : Math.max(0, screenW - winW - dp(8));
        clampPosition();
        try {
            wm.updateViewLayout(root, lp);
        } catch (Exception ignored) {
        }
    }

    private void savePosition() {
        if (appCtx == null || lp == null) {
            return;
        }
        appCtx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putInt(KEY_X, lp.x)
                .putInt(KEY_Y, lp.y)
                .apply();
    }

    public void togglePlay() {
        if (player == null) {
            return;
        }
        if (player.isPlaying()) {
            player.pause();
        } else {
            if (player.getPlaybackState() == Player.STATE_IDLE) {
                player.prepare();
            }
            player.play();
        }
    }

    /**
     * 关闭小窗并同步释放播放器，返回关闭前的状态：{positionMs, bvid, cid}。
     * 没在显示返回 null。hide() 里 player.release() 是同步的，
     * Dart 侧拿到结果时原生已经停声，不会与 App 内播放器叠音。
     */
    public String[] closeAndTakeState() {
        if (!showing && root == null && player == null) {
            return null;
        }
        long pos = 0L;
        if (player != null) {
            try {
                pos = player.getCurrentPosition();
            } catch (Exception ignored) {
            }
        }
        String b = bvid == null ? "" : bvid;
        long c = cid;
        hide();
        return new String[]{String.valueOf(pos), b, String.valueOf(c)};
    }

    public void hide() {
        generation++;
        if (!showing && root == null && player == null) {
            return;
        }
        showing = false;
        savePosition();
        if (player != null) {
            try {
                player.removeListener(this);
            } catch (Exception ignored) {
            }
            try {
                player.release();
            } catch (Exception ignored) {
            }
            player = null;
        }
        if (root != null && wm != null) {
            try {
                wm.removeView(root);
            } catch (Exception ignored) {
            }
        }
        root = null;
        texture = null;
        btnPlay = null;
        loading = null;
    }

    private void openApp() {
        long pos = player == null ? 0L : player.getCurrentPosition();
        savePosition();
        Intent intent = new Intent(appCtx, MainActivity.class);
        intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        intent.putExtra("mini_bvid", bvid);
        intent.putExtra("mini_cid", cid);
        intent.putExtra("mini_pos", pos);
        try {
            appCtx.startActivity(intent);
        } catch (Exception ignored) {
            return;
        }
        MiniWindowService.stop(appCtx);
    }

    private void updatePlayIcon(boolean playing) {
        if (btnPlay == null) {
            return;
        }
        btnPlay.setImageResource(
                playing ? android.R.drawable.ic_media_pause : android.R.drawable.ic_media_play);
    }

    private void setTitleText(String text) {
        if (root == null) {
            return;
        }
        TextView title = root.findViewById(R.id.mini_title);
        if (title != null) {
            title.setText(text);
        }
    }

    private int dp(int value) {
        if (appCtx == null) {
            return value * 2;
        }
        return (int) TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_DIP, value, appCtx.getResources().getDisplayMetrics());
    }

    @Override
    public void onIsPlayingChanged(boolean isPlaying) {
        updatePlayIcon(isPlaying);
    }

    /** 首帧是否真的画上去了：排查黑屏只靠这一条日志就能区分“没拿到流”和“没渲染” */
    @Override
    public void onRenderedFirstFrame() {
        Log.i(TAG, "首帧已渲染 " + (texture == null ? "texture=null" : "texture=ok"));
        if (loading != null) {
            loading.setVisibility(View.GONE);
        }
    }

    @Override
    public void onVideoSizeChanged(androidx.media3.common.VideoSize videoSize) {
        Log.i(TAG, "视频尺寸 " + videoSize.width + "x" + videoSize.height);
    }

    @Override
    public void onPlaybackStateChanged(int state) {
        if (loading != null) {
            loading.setVisibility(
                    state == Player.STATE_BUFFERING ? View.VISIBLE : View.GONE);
        }
    }

    @Override
    public void onPlayerError(PlaybackException error) {
        if (!showing || root == null) {
            return;
        }
        Log.e(TAG, "播放失败 code=" + error.errorCode + " 候选=" + candIdx + "/"
                + videoCands.size(), error);
        if (loading != null) {
            loading.setVisibility(View.GONE);
        }
        // 自动顺延到下一个候选再试，最多两次
        if (retryCount < 2 && candIdx + 1 < videoCands.size()) {
            retryCount++;
            candIdx++;
            String v = videoCands.get(candIdx);
            Log.i(TAG, "换候选重试: " + hostOf(v));
            startPlay(v, resolvedAudio);
            return;
        }
        setTitleText("播放失败(E" + error.errorCode + ")");
    }
}
