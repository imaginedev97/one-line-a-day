package PACKAGE_NAME

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.WindowManager
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/**
 * FlutterFragmentActivity is needed for the fingerprint prompt.
 *
 * Also adds a "canary" key in the Android Keystore that Android itself
 * destroys when a new fingerprint is added to the phone. If the canary is
 * gone, the app knows the fingerprints changed and asks for the recovery
 * phrase instead.
 */
class MainActivity : FlutterFragmentActivity() {
    private val keyAlias = "one_line_a_day_biometric_canary"
    private val pinRequest = 4711
    private var pendingPin: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "one_line_a_day/biometric_guard")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enroll" -> result.success(enroll())
                    "status" -> result.success(status())
                    "confirmCredential" -> confirmCredential(call.argument<String>("reason") ?: "", result)
                    "updateWidget" -> {
                        OneLineWidget.save(
                            this,
                            call.argument<String>("lastSealedDay") ?: "",
                            call.argument<Int>("streak") ?: 0,
                            call.argument<String>("nextUnlockDay") ?: ""
                        )
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        // Hides the vault from screenshots, screen recording and the recent-apps preview.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "one_line_a_day/screen")
            .setMethodCallHandler { call, result ->
                if (call.method == "secure") {
                    val on = call.argument<Boolean>("on") ?: true
                    runOnUiThread {
                        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
    }

    /** The phone's PIN / pattern / password screen only: never a fingerprint. */
    @Suppress("DEPRECATION")
    private fun confirmCredential(reason: String, result: MethodChannel.Result) {
        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!km.isDeviceSecure) {
            result.success(false)
            return
        }
        val intent: Intent? = km.createConfirmDeviceCredentialIntent("Confirm it's you", reason)
        if (intent == null) {
            result.success(false)
            return
        }
        pendingPin?.success(false)
        pendingPin = result
        startActivityForResult(intent, pinRequest)
    }

    @Deprecated("Deprecated in Java")
    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == pinRequest) {
            pendingPin?.success(resultCode == Activity.RESULT_OK)
            pendingPin = null
        }
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun enroll(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return "unsupported"
        return try {
            val ks = keyStore()
            if (ks.containsAlias(keyAlias)) ks.deleteEntry(keyAlias)
            val builder = KeyGenParameterSpec.Builder(
                keyAlias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setUserAuthenticationRequired(true)
                .setInvalidatedByBiometricEnrollment(true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                builder.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
            }
            val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            gen.init(builder.build())
            gen.generateKey()
            "ok"
        } catch (e: Exception) {
            "unsupported"
        }
    }

    /** "ok", "changed", "missing" or "unsupported". */
    private fun status(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return "unsupported"
        return try {
            val key = keyStore().getKey(keyAlias, null) as? SecretKey ?: return "missing"
            Cipher.getInstance("AES/GCM/NoPadding").init(Cipher.ENCRYPT_MODE, key)
            "ok"
        } catch (e: KeyPermanentlyInvalidatedException) {
            "changed"
        } catch (e: Exception) {
            // e.g. "user not authenticated": the key still exists, so nothing changed
            "ok"
        }
    }
}
