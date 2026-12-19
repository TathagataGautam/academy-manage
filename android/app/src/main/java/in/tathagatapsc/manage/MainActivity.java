package in.tathagatapsc.manage;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Message;
import android.util.Base64;
import android.telephony.SmsManager;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;

import java.io.File;
import java.io.FileOutputStream;
import java.util.ArrayList;

/**
 * Tathagata PSC Academy Manage — manage.tathagatapsc.in ka app.
 * Website hi app me khulti hai; farq sirf itna hai ki admission /
 * fees / reminder ka SMS is phone ke SIM se apne aap chala jata
 * hai (koi SMS recharge/gateway nahi). Website JS bridge:
 *   window.AndroidSms.sendSms(queueId, mobile, message)
 * SMS gaya ya nahi, jawab website ko wapas milta hai:
 *   window.__smsResult(queueId, true/false, error)
 */
public class MainActivity extends Activity {
    private static final String HOME = "https://manage.tathagatapsc.in/";
    private static final String SMS_SENT = "in.tathagatapsc.manage.SMS_SENT";
    private static final int REQ_SMS = 101;
    private static final int REQ_FILE = 102;

    private WebView web;
    private ValueCallback<Uri[]> fileCallback;
    private String pendingId, pendingMobile, pendingMessage;
    private BroadcastReceiver smsReceiver;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        web = new WebView(this);
        setContentView(web);

        WebSettings st = web.getSettings();
        st.setJavaScriptEnabled(true);
        st.setDomStorageEnabled(true);
        st.setDatabaseEnabled(true);
        st.setLoadWithOverviewMode(true);
        st.setUseWideViewPort(true);
        st.setSupportZoom(false);
        st.setBuiltInZoomControls(false);
        st.setMediaPlaybackRequiresUserGesture(false);
        // target=_blank wale link (WhatsApp aadi) ke liye — bina iske
        // WebView me wo link dabane par kuchh hota hi nahi tha
        st.setSupportMultipleWindows(true);
        st.setJavaScriptCanOpenWindowsAutomatically(true);
        st.setUserAgentString(st.getUserAgentString() + " TathagataManageApp/1.0");

        web.addJavascriptInterface(new SmsBridge(), "AndroidSms");
        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest req) {
                String url = req.getUrl().toString();
                if (url.startsWith("https://manage.tathagatapsc.in")) return false;
                openExternal(url);
                return true;
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            // Naye panne wala link (target=_blank / window.open):
            // WhatsApp, call, bahar ke link bahar ke app me khulein
            @Override
            public boolean onCreateWindow(WebView view, boolean isDialog,
                                          boolean isUserGesture, Message resultMsg) {
                WebView temp = new WebView(view.getContext());
                temp.setWebViewClient(new WebViewClient() {
                    @Override
                    public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest req) {
                        openExternal(req.getUrl().toString());
                        return true;
                    }
                });
                WebView.WebViewTransport transport =
                        (WebView.WebViewTransport) resultMsg.obj;
                transport.setWebView(temp);
                resultMsg.sendToTarget();
                return true;
            }

            // Logo/photo upload ke liye file chooser
            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> cb,
                                             FileChooserParams params) {
                if (fileCallback != null) fileCallback.onReceiveValue(null);
                fileCallback = cb;
                Intent i = new Intent(Intent.ACTION_GET_CONTENT);
                i.setType("image/*");
                i.addCategory(Intent.CATEGORY_OPENABLE);
                try {
                    startActivityForResult(Intent.createChooser(i, "Photo chuno"), REQ_FILE);
                } catch (Exception e) {
                    fileCallback = null;
                    return false;
                }
                return true;
            }
        });

        smsReceiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context ctx, Intent intent) {
                String id = intent.getStringExtra("queue_id");
                int code = getResultCode();
                if (code == Activity.RESULT_OK) {
                    report(id, true, "");
                } else {
                    String err = code == SmsManager.RESULT_ERROR_NO_SERVICE
                            ? "Network nahi hai" : "SMS nahi gaya (code " + code + ")";
                    report(id, false, err);
                }
            }
        };
        IntentFilter filter = new IntentFilter(SMS_SENT);
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(smsReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(smsReceiver, filter);
        }

        if (savedInstanceState != null) {
            web.restoreState(savedInstanceState);
        } else {
            web.loadUrl(HOME);
        }
        // Pehli baar SMS permission maango taaki auto SMS chal sake
        if (checkSelfPermission(Manifest.permission.SEND_SMS)
                != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.SEND_SMS}, REQ_SMS);
        }
    }

    private void openExternal(String url) {
        // WhatsApp / SMS / call / bahar ke link bahar ke app me khulein
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (Exception e) {
            Toast.makeText(this, "Link nahi khula", Toast.LENGTH_SHORT).show();
        }
    }

    public class SmsBridge {
        @JavascriptInterface
        public boolean isApp() { return true; }

        @JavascriptInterface
        public void sendSms(final String queueId, final String mobile,
                            final String message) {
            runOnUiThread(() -> doSendSms(queueId, mobile, message));
        }

        // WebView me navigator.share nahi hota — share sheet yahan se khulti hai
        @JavascriptInterface
        public void shareText(final String text) {
            runOnUiThread(() -> {
                Intent i = new Intent(Intent.ACTION_SEND);
                i.setType("text/plain");
                i.putExtra(Intent.EXTRA_TEXT, text);
                startActivity(Intent.createChooser(i, "Sajha kijiye"));
            });
        }

        @JavascriptInterface
        public boolean shareFile(final String base64, final String filename,
                                 final String mime) {
            try {
                String name = new File(filename).getName();
                File dir = new File(getCacheDir(), "shared");
                if (!dir.exists()) dir.mkdirs();
                File f = new File(dir, name);
                FileOutputStream out = new FileOutputStream(f);
                out.write(Base64.decode(base64, Base64.DEFAULT));
                out.close();
                Uri uri = Uri.parse("content://in.tathagatapsc.manage.files/" + name);
                runOnUiThread(() -> {
                    Intent i = new Intent(Intent.ACTION_SEND);
                    i.setType(mime != null && !mime.isEmpty() ? mime : "image/png");
                    i.putExtra(Intent.EXTRA_STREAM, uri);
                    i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    startActivity(Intent.createChooser(i, "Sajha kijiye"));
                });
                return true;
            } catch (Exception e) {
                return false;
            }
        }
    }

    private void doSendSms(String queueId, String mobile, String message) {
        if (checkSelfPermission(Manifest.permission.SEND_SMS)
                != PackageManager.PERMISSION_GRANTED) {
            pendingId = queueId; pendingMobile = mobile; pendingMessage = message;
            requestPermissions(new String[]{Manifest.permission.SEND_SMS}, REQ_SMS);
            return;
        }
        try {
            SmsManager sms = Build.VERSION.SDK_INT >= 31
                    ? getSystemService(SmsManager.class)
                    : SmsManager.getDefault();
            ArrayList<String> parts = sms.divideMessage(message);
            ArrayList<PendingIntent> sentIntents = new ArrayList<>();
            for (int i = 0; i < parts.size(); i++) {
                Intent intent = new Intent(SMS_SENT).putExtra("queue_id", queueId);
                int flags = PendingIntent.FLAG_UPDATE_CURRENT
                        | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0);
                // Sirf aakhri hisse par jawab chahiye; baaki par khali intent
                sentIntents.add(i == parts.size() - 1
                        ? PendingIntent.getBroadcast(this, queueId.hashCode(), intent, flags)
                        : null);
            }
            if (parts.size() == 1) {
                sms.sendTextMessage(mobile, null, message, sentIntents.get(0), null);
            } else {
                sms.sendMultipartTextMessage(mobile, null, parts, sentIntents, null);
            }
        } catch (Exception e) {
            report(queueId, false, String.valueOf(e.getMessage()));
        }
    }

    private void report(final String queueId, final boolean ok, final String err) {
        if (queueId == null) return;
        runOnUiThread(() -> {
            String js = "window.__smsResult && window.__smsResult("
                    + jsString(queueId) + "," + ok + "," + jsString(err) + ")";
            web.evaluateJavascript(js, null);
        });
    }

    private static String jsString(String s) {
        if (s == null) return "''";
        return "'" + s.replace("\\", "\\\\").replace("'", "\\'")
                .replace("\n", "\\n").replace("\r", "") + "'";
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions,
                                           int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode != REQ_SMS) return;
        boolean granted = grantResults.length > 0
                && grantResults[0] == PackageManager.PERMISSION_GRANTED;
        if (granted) {
            if (pendingId != null) {
                String id = pendingId, mob = pendingMobile, msg = pendingMessage;
                pendingId = pendingMobile = pendingMessage = null;
                doSendSms(id, mob, msg);
            } else {
                web.reload(); // pending SMS ab apne aap jayenge
            }
        } else {
            if (pendingId != null) {
                report(pendingId, false, "SMS permission nahi mili");
                pendingId = pendingMobile = pendingMessage = null;
            }
            new AlertDialog.Builder(this)
                    .setTitle("SMS permission")
                    .setMessage("SMS permission nahi mili, isliye fees/admission ka SMS "
                            + "SIM se apne aap nahi jayega. Phone Settings > Apps > "
                            + "Tathagata PSC Academy Manage > Permissions me SMS allow kar do.")
                    .setPositiveButton("Samajh gaya", null)
                    .show();
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == REQ_FILE && fileCallback != null) {
            Uri[] result = null;
            if (resultCode == Activity.RESULT_OK && data != null && data.getData() != null) {
                result = new Uri[]{data.getData()};
            }
            fileCallback.onReceiveValue(result);
            fileCallback = null;
        }
    }

    @Override
    public void onBackPressed() {
        if (web.canGoBack()) web.goBack();
        else super.onBackPressed();
    }

    @Override
    protected void onSaveInstanceState(Bundle outState) {
        super.onSaveInstanceState(outState);
        web.saveState(outState);
    }

    @Override
    protected void onDestroy() {
        if (smsReceiver != null) {
            try { unregisterReceiver(smsReceiver); } catch (Exception ignored) { }
        }
        super.onDestroy();
    }
}
