package com.example.av_assistant

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale

class BootGreetingReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return

        val pending = goAsync()
        var engine: TextToSpeech? = null
        try {
            engine = TextToSpeech(context.applicationContext) { status ->
                val tts = engine
                if (status != TextToSpeech.SUCCESS || tts == null) {
                    engine?.shutdown()
                    pending.finish()
                    return@TextToSpeech
                }

                val languageResult = tts.setLanguage(Locale("fa", "IR"))
                if (languageResult == TextToSpeech.LANG_MISSING_DATA ||
                    languageResult == TextToSpeech.LANG_NOT_SUPPORTED
                ) {
                    tts.shutdown()
                    pending.finish()
                    return@TextToSpeech
                }

                tts.setSpeechRate(0.96f)
                tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) = Unit

                    override fun onDone(utteranceId: String?) {
                        tts.shutdown()
                        pending.finish()
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        tts.shutdown()
                        pending.finish()
                    }

                    override fun onError(utteranceId: String?, errorCode: Int) {
                        tts.shutdown()
                        pending.finish()
                    }
                })
                tts.speak(
                    "\u062f\u0631 \u062e\u062f\u0645\u062a\u0645\u060c \u0686\u0647 \u06a9\u0627\u0631\u06cc \u0627\u0646\u062c\u0627\u0645 \u0628\u062f\u0647\u0645\u061f",
                    TextToSpeech.QUEUE_FLUSH,
                    null,
                    "av_boot_greeting"
                )
            }
        } catch (_: Exception) {
            engine?.shutdown()
            pending.finish()
        }
    }
}
