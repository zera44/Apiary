package org.apiary.vosk_flutter;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;

import java.io.BufferedInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.PluginRegistry;

import org.vosk.Model;
import org.vosk.Recognizer;

/**
 * Офлайн-розпізнавання мови Vosk для «Моя пасіка».
 *
 * Методи (канал "vosk_flutter"):
 *  - ready {version}: чи модель уже є (розпакована на телефоні або вкладена в APK);
 *  - unpacked {version}: чи модель уже розпакована на телефоні;
 *  - init {zip, version}: розпакувати архів моделі (вкладений в APK або
 *    скачаний; лише першого разу, скачаний потім видаляється) і завантажити модель;
 *  - permission: чи є дозвіл на мікрофон, за потреби - запитати;
 *  - start: слухати мікрофон; stop: зупинити (прийде остаточний текст);
 *    cancel: зупинити без результату.
 * Події (канал "vosk_flutter/events"): {type: partial|result|final|error, text}.
 *
 * Мікрофон читає власний потік [Session] (а не SpeechService із Vosk SDK: той
 * на помилці читання мікрофона кидає RuntimeException у своєму потоці, і
 * застосунок падає). Усі ресурси сеансу звільняє сам потік, коли закінчує.
 */
public class VoskFlutterPlugin implements FlutterPlugin, ActivityAware,
        MethodChannel.MethodCallHandler, EventChannel.StreamHandler,
        PluginRegistry.RequestPermissionsResultListener {

    private static final int PERMISSION_CODE = 47301;
    private static final int SAMPLE_RATE = 16000;

    private MethodChannel channel;
    private EventChannel events;
    private EventChannel.EventSink sink;
    private Context context;
    private Activity activity;
    private ActivityPluginBinding activityBinding;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService worker = Executors.newSingleThreadExecutor();

    private Model model;
    private String modelVersion;
    private Session speech;
    /** Останній запущений потік мікрофона (може ще завершуватись). */
    private Session lastSession;
    private MethodChannel.Result pendingPermission;

    // ------------------------------------------------------------ життєвий цикл

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "vosk_flutter");
        channel.setMethodCallHandler(this);
        events = new EventChannel(binding.getBinaryMessenger(), "vosk_flutter/events");
        events.setStreamHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        events.setStreamHandler(null);
        sink = null;
        Session s = speech;
        speech = null;
        Model m = model;
        model = null;
        // модель звільняється, коли потік мікрофона (якщо був) уже завершився
        worker.execute(() -> {
            if (s != null) s.cancelAndWait();
            if (m != null) m.close();
        });
        worker.shutdown();
    }

    @Override
    public void onAttachedToActivity(@NonNull ActivityPluginBinding binding) {
        activityBinding = binding;
        activity = binding.getActivity();
        binding.addRequestPermissionsResultListener(this);
    }

    @Override
    public void onDetachedFromActivityForConfigChanges() {
        // поворот екрана: запит дозволу ще триває - відповідь прийде в нову activity
        detachActivity();
    }

    @Override
    public void onReattachedToActivityForConfigChanges(@NonNull ActivityPluginBinding binding) {
        onAttachedToActivity(binding);
    }

    @Override
    public void onDetachedFromActivity() {
        detachActivity();
        // activity закрито: відповідь на запит дозволу вже не прийде - не лишати Dart чекати
        if (pendingPermission != null) {
            pendingPermission.success(hasPermission());
            pendingPermission = null;
        }
    }

    private void detachActivity() {
        if (activityBinding != null) activityBinding.removeRequestPermissionsResultListener(this);
        activityBinding = null;
        activity = null;
    }

    @Override
    public void onListen(Object arguments, EventChannel.EventSink events) {
        sink = events;
    }

    @Override
    public void onCancel(Object arguments) {
        sink = null;
    }

    // ------------------------------------------------------------------ методи

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "init":
                init(call.argument("zip"), call.argument("version"), result);
                break;
            case "ready": {
                String v = call.argument("version");
                result.success(v != null && (new File(modelRoot(v), ".ok").exists() || bundled(v)));
                break;
            }
            case "unpacked": {
                String v = call.argument("version");
                result.success(v != null && new File(modelRoot(v), ".ok").exists());
                break;
            }
            case "permission":
                permission(result);
                break;
            case "start":
                start(result);
                break;
            case "stop":
                if (speech != null) speech.finishListening(); // остаточний текст прийде подією final
                result.success(true);
                break;
            case "cancel":
                cancelSpeech();
                result.success(true);
                break;
            default:
                result.notImplemented();
        }
    }

    /** Модель, вкладена в APK (зараз не вкладається - застосунок її завантажує; запасний шлях). */
    private static String assetOf(String version) {
        return "vosk/" + version + ".zip";
    }

    private boolean bundled(String version) {
        try (InputStream in = context.getAssets().open(assetOf(version))) {
            return true;
        } catch (IOException e) {
            return false;
        }
    }

    private File modelRoot(String version) {
        return new File(context.getFilesDir(), "vosk/" + version.replaceAll("[^A-Za-z0-9._-]", "_"));
    }

    /**
     * Завантажити модель [version]. Якщо її ще не розпаковано - розпакувати
     * скачаний архів [zip] (після цього архів видаляється), а без нього - вкладений в APK.
     */
    private void init(String zip, String version, MethodChannel.Result result) {
        if (version == null) {
            result.error("ARGS", "version обов'язковий", null);
            return;
        }
        if (model != null && version.equals(modelVersion)) {
            result.success(true);
            return;
        }
        worker.execute(() -> {
            try {
                File dir = unpack(zip, version);
                Model m = new Model(dir.getAbsolutePath());
                main.post(() -> {
                    Model old = model;
                    model = m;
                    modelVersion = version;
                    result.success(true);
                    if (old != null && !worker.isShutdown()) {
                        // стара модель могла ще слухати - закрити після сеансу
                        Session s = speech;
                        speech = null;
                        worker.execute(() -> {
                            if (s != null) s.cancelAndWait();
                            old.close();
                        });
                    }
                });
            } catch (Throwable e) { // і нативні помилки (JNA, брак пам'яті) - відповідь Dart має прийти
                boolean missing = e instanceof IOException && "NOMODEL".equals(e.getMessage());
                // файли моделі не читаються (пошкоджені; Vosk кидає IOException) -
                // прибрати їх, щоб застосунок запропонував скачати заново. Нативні
                // помилки (брак пам'яті тощо) файлів не чіпають.
                boolean noSpace = e instanceof IOException && "NOSPACE".equals(e.getMessage());
                boolean broken = !missing && !noSpace && e instanceof IOException;
                if (broken) deleteTree(modelRoot(version));
                String code = missing ? "NOMODEL" : noSpace ? "NOSPACE" : broken ? "MODEL" : "LOAD";
                main.post(() -> result.error(code, String.valueOf(e.getMessage()), null));
            }
        });
    }

    /**
     * Розпакувати zip-модель [zipPath] у [root] (лише першого разу: позначка
     * ".ok" ставиться після повного розпакування). Повертає теку моделі
     * (єдина тека верхнього рівня архіву або сам [root]).
     */
    private File unpack(String zipPath, String version) throws IOException {
        File root = modelRoot(version);
        File ok = new File(root, ".ok");
        if (ok.exists() && zipPath != null) {
            //noinspection ResultOfMethodCallIgnored
            new File(zipPath).delete(); // модель уже розпакована - архів зайвий
        }
        if (!ok.exists()) {
            boolean fromZip = zipPath != null && new File(zipPath).isFile();
            if (!fromZip && !bundled(version)) throw new IOException("NOMODEL");
            deleteTree(root);
            // розпакована модель утричі більша за архів: забракне місця - сказати одразу, архів лишити
            if (fromZip && context.getFilesDir().getUsableSpace() < new File(zipPath).length() * 7 / 2) {
                throw new IOException("NOSPACE");
            }
            if (!root.mkdirs() && !root.isDirectory()) throw new IOException("не вдалося створити " + root);
            // старі версії моделі більше не потрібні
            File[] old = root.getParentFile().listFiles();
            if (old != null) {
                for (File f : old) {
                    if (!f.equals(root)) deleteTree(f);
                }
            }
            String canonRoot = root.getCanonicalPath() + File.separator;
            byte[] buf = new byte[1 << 16];
            try (InputStream in = new BufferedInputStream(
                    fromZip ? new FileInputStream(zipPath) : context.getAssets().open(assetOf(version)), 1 << 16);
                 ZipInputStream zip = new ZipInputStream(in)) {
                ZipEntry e;
                while ((e = zip.getNextEntry()) != null) {
                    File out = new File(root, e.getName());
                    // захист від шляхів на кшталт ../
                    if (!out.getCanonicalPath().startsWith(canonRoot)) throw new IOException("поганий шлях у архіві");
                    if (e.isDirectory()) {
                        out.mkdirs();
                        continue;
                    }
                    File parent = out.getParentFile();
                    if (parent != null) parent.mkdirs();
                    try (OutputStream os = new FileOutputStream(out)) {
                        int n;
                        while ((n = zip.read(buf)) > 0) os.write(buf, 0, n);
                    }
                }
            }
            if (!ok.createNewFile() && !ok.exists()) throw new IOException("не вдалося записати позначку");
            //noinspection ResultOfMethodCallIgnored
            if (fromZip) new File(zipPath).delete(); // друга копія моделі на телефоні не потрібна
        }
        File[] items = root.listFiles(f -> f.isDirectory());
        File[] all = root.listFiles(f -> !f.getName().equals(".ok"));
        if (items != null && all != null && items.length == 1 && all.length == 1) return items[0];
        return root;
    }

    private static void deleteTree(File f) {
        if (f == null || !f.exists()) return;
        File[] kids = f.listFiles();
        if (kids != null) {
            for (File k : kids) deleteTree(k);
        }
        //noinspection ResultOfMethodCallIgnored
        f.delete();
    }

    private boolean hasPermission() {
        return Build.VERSION.SDK_INT < 23
                || context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED;
    }

    private void permission(MethodChannel.Result result) {
        if (hasPermission()) {
            result.success(true);
            return;
        }
        if (activity == null || Build.VERSION.SDK_INT < 23) {
            result.success(false);
            return;
        }
        if (pendingPermission != null) pendingPermission.success(false);
        pendingPermission = result;
        activity.requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, PERMISSION_CODE);
    }

    @Override
    public boolean onRequestPermissionsResult(int requestCode, @NonNull String[] permissions, @NonNull int[] grantResults) {
        if (requestCode != PERMISSION_CODE) return false;
        MethodChannel.Result r = pendingPermission;
        pendingPermission = null;
        if (r != null) {
            r.success(grantResults.length > 0 && grantResults[0] == PackageManager.PERMISSION_GRANTED);
        }
        return true;
    }

    @SuppressLint("MissingPermission") // дозвіл перевірено нижче (hasPermission)
    private void start(MethodChannel.Result result) {
        if (model == null) {
            result.error("NOTLOADED", "модель не завантажено", null);
            return;
        }
        if (!hasPermission()) {
            result.error("PERMISSION", "немає дозволу на мікрофон", null);
            return;
        }
        cancelSpeech();
        // попередній потік ще тримає мікрофон (до 0,2 с) - дочекатися, інакше на
        // старих Android новий запис не відкриється («мікрофон зайнятий»)
        Session prev = lastSession;
        if (prev != null && prev.isAlive()) {
            try {
                prev.join(500);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }
        Recognizer rec = null;
        AudioRecord audio = null;
        try {
            rec = new Recognizer(model, SAMPLE_RATE);
            int min = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT);
            int chunk = SAMPLE_RATE / 5; // 0,2 с звуку (у відліках)
            audio = new AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT,
                    Math.max(min, chunk * 2 * 2));
            if (audio.getState() != AudioRecord.STATE_INITIALIZED) {
                throw new IOException("мікрофон недоступний");
            }
            Session s = new Session(rec, audio, chunk);
            speech = s;
            lastSession = s;
            s.start();
            result.success(true);
        } catch (Throwable e) {
            if (audio != null) audio.release();
            if (rec != null) rec.close();
            result.error("START", String.valueOf(e.getMessage()), null);
        }
    }

    private void cancelSpeech() {
        Session s = speech;
        speech = null;
        if (s != null) s.cancelListening();
    }

    private void send(Session from, String type, String text, boolean last) {
        main.post(() -> {
            if (speech != from) return; // подія старого сеансу
            if (last) speech = null;
            if (sink == null) return;
            Map<String, Object> m = new HashMap<>();
            m.put("type", type);
            m.put("text", text);
            sink.success(m);
        });
    }

    /**
     * Один сеанс слухання - окремий потік: читає мікрофон, віддає звук Vosk і
     * надсилає проміжний/готовий текст. Події старого сеансу нового не чіпають.
     * Мікрофон і Recognizer звільняє сам потік наприкінці.
     */
    private class Session extends Thread {
        private final Recognizer recognizer;
        private final AudioRecord audio;
        private final short[] buffer;
        private volatile boolean stopRequested;
        private volatile boolean cancelled;

        Session(Recognizer recognizer, AudioRecord audio, int chunk) {
            super("vosk-mic");
            this.recognizer = recognizer;
            this.audio = audio;
            this.buffer = new short[chunk];
        }

        /** Дослухати: потік завершиться й надішле остаточний текст. */
        void finishListening() {
            stopRequested = true;
        }

        /** Перервати без результату. */
        void cancelListening() {
            cancelled = true;
            stopRequested = true;
        }

        /** Перервати й дочекатися кінця потоку (перед закриттям моделі). */
        void cancelAndWait() {
            cancelListening();
            try {
                join(3000);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }

        @Override
        public void run() {
            try {
                audio.startRecording();
                if (audio.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING) {
                    send(this, "error", "мікрофон зайнятий іншою програмою", true);
                    return;
                }
                while (!stopRequested) {
                    int n = audio.read(buffer, 0, buffer.length);
                    if (n < 0) {
                        send(this, "error", "помилка читання мікрофона (" + n + ")", true);
                        return;
                    }
                    if (n == 0 || cancelled) continue;
                    if (recognizer.acceptWaveForm(buffer, n)) {
                        send(this, "result", recognizer.getResult(), false);
                    } else {
                        send(this, "partial", recognizer.getPartialResult(), false);
                    }
                }
                if (!cancelled) send(this, "final", recognizer.getFinalResult(), true);
            } catch (Throwable t) {
                send(this, "error", String.valueOf(t.getMessage()), true);
            } finally {
                try {
                    audio.stop();
                } catch (Throwable ignored) {
                    // мікрофон і не запускався
                }
                audio.release();
                recognizer.close();
            }
        }
    }
}
