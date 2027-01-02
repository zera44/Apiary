package org.apiary.vulyk_android;

import android.app.Activity;
import android.content.Context;
import android.view.WindowManager;

import androidx.annotation.NonNull;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Методи (канал "vulyk_android"):
 *  - keepScreenOn {on}: екран не гасне (обхід голосом: телефон лежить біля вулика, його не торкаються);
 *  - widget {title, note}: написи віджета «Почати обхід».
 */
public class VulykAndroidPlugin implements FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private Context context;
    private Activity activity;
    private boolean keepOn;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "vulyk_android");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "keepScreenOn":
                keepOn = Boolean.TRUE.equals(call.argument("on"));
                applyKeepOn();
                result.success(true);
                break;
            case "widget":
                context.getSharedPreferences(RoundWidget.PREFS, Context.MODE_PRIVATE).edit()
                        .putString("title", call.<String>argument("title"))
                        .putString("note", call.<String>argument("note"))
                        .apply();
                RoundWidget.refresh(context);
                result.success(true);
                break;
            default:
                result.notImplemented();
        }
    }

    private void applyKeepOn() {
        if (activity == null) return;
        if (keepOn) {
            activity.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        } else {
            activity.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        }
    }

    @Override
    public void onAttachedToActivity(@NonNull ActivityPluginBinding binding) {
        activity = binding.getActivity();
        applyKeepOn();
    }

    @Override
    public void onDetachedFromActivityForConfigChanges() {
        activity = null;
    }

    @Override
    public void onReattachedToActivityForConfigChanges(@NonNull ActivityPluginBinding binding) {
        onAttachedToActivity(binding);
    }

    @Override
    public void onDetachedFromActivity() {
        activity = null;
    }
}
