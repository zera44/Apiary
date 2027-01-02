package org.apiary.vulyk_android;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;
import android.view.View;
import android.widget.RemoteViews;

/**
 * Віджет «Почати обхід»: один дотик на екрані телефона відкриває Vulyk одразу на камері обходу
 * (посилання vulyk://round). Написи дає застосунок ({@link VulykAndroidPlugin}, метод widget).
 */
public class RoundWidget extends AppWidgetProvider {
    static final String PREFS = "vulyk_widget";

    @Override
    public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        for (int id : ids) manager.updateAppWidget(id, views(context));
    }

    /** Оновити всі поставлені віджети. */
    static void refresh(Context context) {
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        if (manager == null) return;
        int[] ids = manager.getAppWidgetIds(new ComponentName(context, RoundWidget.class));
        for (int id : ids) manager.updateAppWidget(id, views(context));
    }

    private static RemoteViews views(Context context) {
        RemoteViews v = new RemoteViews(context.getPackageName(), R.layout.vulyk_round_widget);
        SharedPreferences p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        String title = p.getString("title", null);
        String note = p.getString("note", null);
        if (title != null && !title.isEmpty()) v.setTextViewText(R.id.vulyk_widget_title, title);
        boolean has = note != null && !note.isEmpty();
        if (has) v.setTextViewText(R.id.vulyk_widget_note, note);
        v.setViewVisibility(R.id.vulyk_widget_note, has ? View.VISIBLE : View.GONE);

        Intent open = new Intent(Intent.ACTION_VIEW, Uri.parse("vulyk://round"));
        open.setPackage(context.getPackageName());
        open.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= 23) flags |= PendingIntent.FLAG_IMMUTABLE;
        v.setOnClickPendingIntent(R.id.vulyk_widget_root, PendingIntent.getActivity(context, 0, open, flags));
        return v;
    }
}
