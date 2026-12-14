package com.example.piliplus;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.IBinder;

import androidx.annotation.Nullable;

import java.util.ArrayList;
import java.util.List;

/**
 * 悬浮窗保活用的前台 Service：持有窗口与播放器的生命周期，App 退到后台也继续。
 */
public class MiniWindowService extends Service {
    private static final String CHANNEL_ID = "mini_window";
    private static final int NOTI_ID = 12138;

    static final String EXTRA_VIDEO_URLS = "video_urls";
    static final String EXTRA_AUDIO_URLS = "audio_urls";
    static final String EXTRA_TITLE = "title";
    static final String EXTRA_BVID = "bvid";
    static final String EXTRA_CID = "cid";
    static final String EXTRA_POS = "pos";
    static final String EXTRA_VW = "vw";
    static final String EXTRA_VH = "vh";

    @Nullable
    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        createChannel();
        try {
            startForeground(NOTI_ID, buildNotification());
        } catch (Exception ignored) {
        }
        if (intent != null) {
            ArrayList<String> videoUrls = intent.getStringArrayListExtra(EXTRA_VIDEO_URLS);
            if (videoUrls != null && !videoUrls.isEmpty()) {
                ArrayList<String> audioUrls = intent.getStringArrayListExtra(EXTRA_AUDIO_URLS);
                MiniWindowManager.get().show(
                        this,
                        videoUrls,
                        audioUrls == null ? new ArrayList<>() : audioUrls,
                        intent.getStringExtra(EXTRA_TITLE),
                        intent.getStringExtra(EXTRA_BVID),
                        intent.getLongExtra(EXTRA_CID, 0L),
                        intent.getLongExtra(EXTRA_POS, 0L),
                        intent.getIntExtra(EXTRA_VW, 16),
                        intent.getIntExtra(EXTRA_VH, 9));
            }
        }
        return START_NOT_STICKY;
    }

    @Override
    public void onDestroy() {
        MiniWindowManager.get().hide();
        super.onDestroy();
    }

    public static void start(Context ctx, List<String> videoUrls, List<String> audioUrls,
                             String title, String bvid, long cid, long posMs, int vw, int vh) {
        if (ctx == null || videoUrls == null || videoUrls.isEmpty()) {
            return;
        }
        Intent intent = new Intent(ctx, MiniWindowService.class);
        intent.putStringArrayListExtra(EXTRA_VIDEO_URLS, new ArrayList<>(videoUrls));
        intent.putStringArrayListExtra(
                EXTRA_AUDIO_URLS,
                new ArrayList<>(audioUrls == null ? new ArrayList<>() : audioUrls));
        intent.putExtra(EXTRA_TITLE, title);
        intent.putExtra(EXTRA_BVID, bvid);
        intent.putExtra(EXTRA_CID, cid);
        intent.putExtra(EXTRA_POS, posMs);
        intent.putExtra(EXTRA_VW, vw);
        intent.putExtra(EXTRA_VH, vh);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            ctx.startForegroundService(intent);
        } else {
            ctx.startService(intent);
        }
    }

    public static void stop(Context ctx) {
        if (ctx == null) {
            return;
        }
        ctx.stopService(new Intent(ctx, MiniWindowService.class));
    }

    private void createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null && nm.getNotificationChannel(CHANNEL_ID) == null) {
                NotificationChannel channel = new NotificationChannel(
                        CHANNEL_ID, "悬浮窗播放", NotificationManager.IMPORTANCE_LOW);
                channel.setShowBadge(false);
                channel.setSound(null, null);
                nm.createNotificationChannel(channel);
            }
        }
    }

    private Notification buildNotification() {
        Notification.Builder builder;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder = new Notification.Builder(this, CHANNEL_ID);
        } else {
            builder = new Notification.Builder(this);
        }
        return builder
                .setContentTitle("PiliPlus max")
                .setContentText("悬浮窗播放中")
                .setSmallIcon(android.R.drawable.ic_media_play)
                .setOngoing(true)
                .build();
    }
}
