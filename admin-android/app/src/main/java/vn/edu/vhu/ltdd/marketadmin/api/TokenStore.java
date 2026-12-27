package vn.edu.vhu.ltdd.marketadmin.api;

import android.content.Context;
import android.content.SharedPreferences;

public class TokenStore {
    private static final String PREF_NAME = "market_admin_prefs";
    private static final String KEY_TOKEN = "jwt_token";

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext()
                .getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE);
    }

    public static void luuToken(Context context, String token) {
        prefs(context).edit().putString(KEY_TOKEN, token).apply();
    }

    public static String layToken(Context context) {
        return prefs(context).getString(KEY_TOKEN, "");
    }

    public static void xoaToken(Context context) {
        prefs(context).edit().remove(KEY_TOKEN).commit();
    }
}