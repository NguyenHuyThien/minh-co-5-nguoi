package vn.edu.vhu.ltdd.marketadmin.api;

import android.content.Context;
import android.content.SharedPreferences;

public class TokenStore {
    private static final String PREF_NAME = "market_admin_prefs";
    private static final String KEY_TOKEN = "jwt_token";

    public static void luuToken(Context context, String token) {
        SharedPreferences prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE);
        prefs.edit().putString(KEY_TOKEN, token).apply();
    }

    public static String layToken(Context context) {
        SharedPreferences prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE);
        return prefs.getString(KEY_TOKEN, "");
    }

    public static void xoaToken(Context context) {
        SharedPreferences prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE);
        prefs.edit().remove(KEY_TOKEN).apply();
    }
}