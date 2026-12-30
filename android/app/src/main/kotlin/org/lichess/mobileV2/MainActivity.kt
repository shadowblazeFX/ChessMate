package org.lichess.mobileV2

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Rect
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.PlaybackParams
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import android.util.Base64
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.ViewCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

class MainActivity : FlutterActivity() {
  private val GESTURES_CHANNEL = "mobile.lichess.org/gestures_exclusion"
  private val SYSTEM_CHANNEL = "mobile.lichess.org/system"
  private val SHARE_CHANNEL = "mobile.lichess.org/share"
  private val SHARE_EVENTS_CHANNEL = "mobile.lichess.org/share/events"
  private val TTS_CHANNEL = "mobile.lichess.org/tts"
  private val WEBVIEW_VIEW_TYPE = "mobile.lichess.org/in_app_webview"

  private var tts: TextToSpeech? = null
  private var ttsChannel: MethodChannel? = null
  private var mediaPlayer: MediaPlayer? = null
  private var audioFocusRequest: AudioFocusRequest? = null
  private var pendingLocalChunks: Int = 0
  private var isLocalSpeaking: Boolean = false
  private var lastUtteranceId: String? = null
  private var activeUtteranceGroup: Long = 0L
  private val hfRequestSeq = AtomicLong(0L)
  private val executor = Executors.newSingleThreadExecutor()

  // Fullscreen HTML5 / YouTube video overlay state
  private var customVideoView: View? = null
  private var customVideoCallback: WebChromeClient.CustomViewCallback? = null

  private var initialPgn: String? = null
  private var shareEventSink: EventChannel.EventSink? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    installSplashScreen()
    initialPgn = readPgnFromIntent(intent)
    super.onCreate(savedInstanceState)
  }

  override fun onDestroy() {
    stopAllSpeech()
    tts?.shutdown()
    tts = null
    executor.shutdownNow()
    hideFullscreenVideo()
    super.onDestroy()
  }

  @Suppress("DEPRECATION")
  override fun onBackPressed() {
    if (customVideoView != null) {
      hideFullscreenVideo()
      return
    }
    super.onBackPressed()
  }

  fun showFullscreenVideo(view: View, callback: WebChromeClient.CustomViewCallback) {
    if (customVideoView != null) {
      callback.onCustomViewHidden()
      return
    }
    customVideoView = view
    customVideoCallback = callback
    val decor = window.decorView as FrameLayout
    val container = FrameLayout(this).apply {
      setBackgroundColor(Color.BLACK)
      addView(
        view,
        FrameLayout.LayoutParams(
          ViewGroup.LayoutParams.MATCH_PARENT,
          ViewGroup.LayoutParams.MATCH_PARENT,
        ),
      )
    }
    decor.addView(
      container,
      FrameLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT,
        ViewGroup.LayoutParams.MATCH_PARENT,
      ),
    )
    customVideoView = container
  }

  fun hideFullscreenVideo() {
    val view = customVideoView ?: return
    val decor = window.decorView as FrameLayout
    decor.removeView(view)
    customVideoView = null
    customVideoCallback?.onCustomViewHidden()
    customVideoCallback = null
  }

  override fun onNewIntent(intent: Intent) {
    setIntent(intent)
    super.onNewIntent(intent)
    readPgnFromIntent(intent)?.let { pgn ->
      val sink = shareEventSink
      if (sink != null) sink.success(pgn) else initialPgn = pgn
    }
  }

  private fun readPgnFromIntent(intent: Intent?): String? {
    if (intent?.action == Intent.ACTION_SEND) {
      val text = intent.getStringExtra(Intent.EXTRA_TEXT)
      if (!text.isNullOrBlank()) return text
    }
    val uri: Uri? = when (intent?.action) {
      Intent.ACTION_VIEW -> intent.data
      Intent.ACTION_SEND -> {
        @Suppress("DEPRECATION")
        intent.getParcelableExtra(Intent.EXTRA_STREAM)
      }
      else -> null
    }
    return uri?.let {
      try {
        contentResolver.openInputStream(it)?.use { stream ->
          stream.readBytes().toString(Charsets.UTF_8)
        }
      } catch (e: Exception) {
        Log.w("SharePgn", "Failed to read shared PGN", e)
        null
      }
    }
  }

  private fun requestSpeechAudioFocus() {
    try {
      val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        val attrs = AudioAttributes.Builder()
          .setUsage(AudioAttributes.USAGE_MEDIA)
          .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
          .build()
        val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
          .setAudioAttributes(attrs)
          .setAcceptsDelayedFocusGain(false)
          .setOnAudioFocusChangeListener { change ->
            // Ignore transient ducks so Coach Voice never stops mid-sentence.
            if (change == AudioManager.AUDIOFOCUS_LOSS) {
              stopAllSpeech()
              emitTtsEvent("onSpeechDone")
            }
          }
          .build()
        audioFocusRequest = req
        am.requestAudioFocus(req)
      }
    } catch (_: Exception) {}
  }

  private fun abandonSpeechAudioFocus() {
    try {
      val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
      }
      audioFocusRequest = null
    } catch (_: Exception) {}
  }

  private fun releaseMediaPlayer() {
    try {
      mediaPlayer?.stop()
    } catch (_: Exception) {}
    try {
      mediaPlayer?.release()
    } catch (_: Exception) {}
    mediaPlayer = null
  }

  private fun stopAllSpeech() {
    activeUtteranceGroup += 1L
    hfRequestSeq.incrementAndGet()
    releaseMediaPlayer()
    pendingLocalChunks = 0
    isLocalSpeaking = false
    lastUtteranceId = null
    try {
      tts?.stop()
    } catch (_: Exception) {}
    abandonSpeechAudioFocus()
  }

  private fun splitIntoSpeechChunks(raw: String, maxLen: Int = 280): List<String> {
    val clean = raw.replace(Regex("\\s+"), " ").trim()
    if (clean.isEmpty()) return emptyList()
    if (clean.length <= maxLen) return listOf(clean)
    val sentences = clean.split(Regex("(?<=[.!?])\\s+"))
    val chunks = mutableListOf<String>()
    val cur = StringBuilder()
    for (s in sentences) {
      val part = s.trim()
      if (part.isEmpty()) continue
      if (cur.isNotEmpty() && cur.length + 1 + part.length > maxLen) {
        chunks.add(cur.toString())
        cur.clear()
      }
      if (part.length > maxLen) {
        if (cur.isNotEmpty()) {
          chunks.add(cur.toString())
          cur.clear()
        }
        var start = 0
        while (start < part.length) {
          val end = (start + maxLen).coerceAtMost(part.length)
          chunks.add(part.substring(start, end))
          start = end
        }
      } else {
        if (cur.isNotEmpty()) cur.append(" ")
        cur.append(part)
      }
    }
    if (cur.isNotEmpty()) chunks.add(cur.toString())
    return chunks
  }

  private fun detectVoiceGender(v: Voice): String {
    val n = v.name.lowercase(Locale.US)
    // 1. Explicit gender tags in voice name always win (e.g. #female_1, #male_2, wavenet-f, etc.)
    if (Regex("(^|[#\\-_\\s])(female|woman|girl|zira|aria|jenny|samantha|victoria|karen|moira|tessa|serena|kate)([#\\-_\\s\\d]|$)").containsMatchIn(n)) {
      return "female"
    }
    if (Regex("(^|[#\\-_\\s])(male|man|boy|david|mark|george|daniel|oliver|arthur|alex|fred|rishi|aaron)([#\\-_\\s\\d]|$)").containsMatchIn(n)) {
      return "male"
    }
    // 2. Verified Google Speech Services speaker-code lookup (en-us/en-gb/en-in/en-au)
    val femaleCodes = setOf(
      "tpc", "tpf", "iog", "sfb", "oaf", "ova",       // en-US female
      "gba", "gbc", "gbg", "fis",                      // en-GB female
      "ena", "enc", "ahp", "cxx",                      // en-IN female
      "aua", "auc", "afh",                             // en-AU female
    )
    val maleCodes = setOf(
      "tpd", "iom", "iol", "sfe", "oam",              // en-US male
      "gbb", "gbd", "rjs",                             // en-GB male
      "end", "ene", "cfz",                             // en-IN male
      "aub", "aud",                                    // en-AU male
    )
    val m = Regex("en-[a-z]{2}-x-([a-z]{3})").find(n)
      ?: Regex("-(?:x-)?([a-z]{3})(?:[#\\-]|$)").find(n)
    val code = m?.groupValues?.getOrNull(1)
    if (code != null) {
      if (code in femaleCodes) return "female"
      if (code in maleCodes) return "male"
    }
    return "unknown"
  }

  private fun installedEnglishVoices(): List<Voice> {
    val voices = try {
      tts?.voices?.toList() ?: emptyList()
    } catch (_: Exception) {
      emptyList()
    }
    return voices
      .filter { v ->
        v.locale.language.equals("en", ignoreCase = true) &&
          !(v.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) ?: false)
      }
      // Prefer FAST on-device local voices first (instant playback, zero network lag), then highest quality!
      .sortedWith(
        compareBy<Voice> { it.isNetworkConnectionRequired }
          .thenByDescending { it.quality }
          .thenBy { it.name },
      )
  }

  private fun pickBestVoice(preferredName: String?, coachId: String? = null): Voice? {
    val ranked = installedEnglishVoices()
    if (ranked.isEmpty()) return null

    // Always honor explicit user-chosen voice for this coach/session if installed!
    if (!preferredName.isNullOrBlank()) {
      ranked.firstOrNull { it.name == preferredName }?.let { return it }
    }

    if (!coachId.isNullOrBlank()) {
      val id = coachId.lowercase(Locale.ROOT)
      val wantGender = if (id == "opening") "female" else "male"
      val preferredCountries = when (id) {
        "tactical" -> listOf("IN", "GB", "US", "AU") // Coach Vishy — Male, crisp Indian/Commonwealth
        "mentor" -> listOf("US", "CA", "AU", "GB")   // Coach David — Male, warm American
        "opening" -> listOf("US", "GB", "IN", "AU")  // Coach Maya — Female, clear expressive
        "endgame" -> listOf("GB", "AU", "US", "IN")  // Coach Viktor — Male, deep British GM
        else -> listOf("US", "GB", "IN", "AU")
      }

      // STRICT gender pool — NEVER mix male and female voices when same-gender voices exist!
      val sameGender = ranked.filter { detectVoiceGender(it) == wantGender }
      if (sameGender.isNotEmpty()) {
        // Assign distinct voices across the 3 male coaches so every coach has a unique voice ID.
        if (wantGender == "male") {
          val maleOrder = listOf("tactical", "mentor", "endgame")
          val assigned = mutableMapOf<String, Voice>()
          val usedNames = mutableSetOf<String>()
          for (cid in maleOrder) {
            val prefs = when (cid) {
              "tactical" -> listOf("IN", "GB", "US", "AU")
              "mentor" -> listOf("US", "CA", "AU", "GB")
              else -> listOf("GB", "AU", "US", "IN")
            }
            var chosen: Voice? = null
            for (cc in prefs) {
              chosen = sameGender.firstOrNull {
                it.locale.country.equals(cc, ignoreCase = true) && it.name !in usedNames
              }
              if (chosen != null) break
            }
            if (chosen == null) {
              chosen = sameGender.firstOrNull { it.name !in usedNames }
            }
            if (chosen == null) {
              val fallbackIdx = maleOrder.indexOf(cid).coerceAtLeast(0)
              chosen = sameGender[fallbackIdx % sameGender.size]
            }
            assigned[cid] = chosen
            usedNames.add(chosen.name)
          }
          assigned[id]?.let { return it }
        }
        // Female coach (Coach Maya) or fallback within exact same gender:
        for (cc in preferredCountries) {
          sameGender.firstOrNull { it.locale.country.equals(cc, ignoreCase = true) }?.let { return it }
        }
        return sameGender.first()
      }

      // Only if device has zero recognized voices of that gender, use unknown-gender voices (still avoiding known opposite gender!)
      val neutralPool = ranked.filter { detectVoiceGender(it) == "unknown" }
      if (neutralPool.isNotEmpty()) {
        for (cc in preferredCountries) {
          neutralPool.firstOrNull { it.locale.country.equals(cc, ignoreCase = true) }?.let { return it }
        }
        return neutralPool.first()
      }
      return ranked.first()
    }

    return ranked.firstOrNull()
  }

  private fun listRankedVoices(): List<Map<String, Any>> {
    return installedEnglishVoices()
      .take(60)
      .map { v ->
        val gender = detectVoiceGender(v)
        val genderTag = when (gender) {
          "female" -> "Female"
          "male" -> "Male"
          else -> "Auto"
        }
        val qualityLabel = when {
          v.quality >= Voice.QUALITY_VERY_HIGH -> "HD"
          v.quality >= Voice.QUALITY_HIGH -> "High"
          else -> "Std"
        }
        val kind = if (v.isNetworkConnectionRequired) "Cloud" else "Instant"
        val country = v.locale.country.ifBlank { "EN" }
        mapOf(
          "name" to v.name,
          "locale" to "${v.locale.language}-${v.locale.country}",
          "quality" to v.quality,
          "isNetwork" to v.isNetworkConnectionRequired,
          "gender" to gender,
          "label" to "$genderTag · $country · $kind $qualityLabel (${v.name.takeLast(10)})",
        )
      }
  }

  private fun emitTtsEvent(method: String, args: Any? = null) {
    runOnUiThread {
      try {
        ttsChannel?.invokeMethod(method, args)
      } catch (_: Exception) {}
    }
  }

  private fun kokoroVoiceForCoach(coachId: String?, requestedVoice: String?): String {
    if (!requestedVoice.isNullOrBlank() && requestedVoice.contains("_")) {
      return requestedVoice.trim()
    }
    return when (coachId?.lowercase(Locale.ROOT)) {
      "tactical" -> "bm_lewis"   // Coach Vishy: calm, analytical
      "mentor" -> "am_michael"   // Coach David: warm American mentor
      "opening" -> "af_heart"    // Coach Maya: expressive female voice
      "endgame" -> "bm_george"   // Coach Viktor: crisp British grandmaster
      else -> "am_michael"
    }
  }

  private fun isValidAudioBytes(bytes: ByteArray): Boolean {
    if (bytes.size < 512) return false
    val h0 = bytes[0].toInt() and 0xFF
    val h1 = bytes[1].toInt() and 0xFF
    val h2 = bytes[2].toInt() and 0xFF
    val h3 = bytes[3].toInt() and 0xFF
    val isRiff = h0 == 'R'.code && h1 == 'I'.code && h2 == 'F'.code && h3 == 'F'.code
    val isId3 = h0 == 'I'.code && h1 == 'D'.code && h2 == '3'.code
    val isOgg = h0 == 'O'.code && h1 == 'g'.code && h2 == 'g'.code && h3 == 'S'.code
    val isFlac = h0 == 'f'.code && h1 == 'L'.code && h2 == 'a'.code && h3 == 'C'.code
    val isMp3Sync = h0 == 0xFF && (h1 and 0xE0) == 0xE0
    return isRiff || isId3 || isOgg || isFlac || isMp3Sync
  }

  private fun fetchHfGradioAudio(
    baseUrl: String,
    apiName: String,
    text: String,
    voice: String,
    speed: Double,
    reqId: Long,
  ): ByteArray? {
    if (hfRequestSeq.get() != reqId) return null
    val postUrl = URL("$baseUrl/gradio_api/call/$apiName")
    val postConn = (postUrl.openConnection() as HttpURLConnection).apply {
      requestMethod = "POST"
      connectTimeout = 9000
      readTimeout = 12000
      doOutput = true
      setRequestProperty("Content-Type", "application/json")
      setRequestProperty("User-Agent", "ChessMate/2.0")
    }
    val payload = JSONObject().apply {
      put("data", JSONArray().put(text).put(voice).put(speed))
    }.toString()
    OutputStreamWriter(postConn.outputStream, Charsets.UTF_8).use { it.write(payload) }
    val postCode = postConn.responseCode
    val postBody = (if (postCode in 200..299) postConn.inputStream else postConn.errorStream)
      ?.bufferedReader()?.use { it.readText() } ?: ""
    postConn.disconnect()
    if (postCode !in 200..299 || hfRequestSeq.get() != reqId) return null

    val eventId = JSONObject(postBody).optString("event_id", "")
    if (eventId.isBlank()) return null

    val sseUrl = URL("$baseUrl/gradio_api/call/$apiName/$eventId")
    val sseConn = (sseUrl.openConnection() as HttpURLConnection).apply {
      requestMethod = "GET"
      connectTimeout = 9000
      readTimeout = 22000
      setRequestProperty("Accept", "text/event-stream")
      setRequestProperty("User-Agent", "ChessMate/2.0")
    }
    var audioUrl = ""
    var audioPath = ""
    var sawComplete = false
    try {
      sseConn.inputStream.bufferedReader(Charsets.UTF_8).use { reader ->
        while (hfRequestSeq.get() == reqId) {
          val line = reader.readLine() ?: break
          if (line.startsWith("event: complete")) {
            sawComplete = true
          } else if (line.startsWith("event: error")) {
            break
          } else if (sawComplete && line.startsWith("data: ")) {
            val arr = JSONArray(line.substring(6).trim())
            if (arr.length() > 0) {
              val item = arr.optJSONObject(0)
              if (item != null) {
                audioUrl = item.optString("url", "")
                audioPath = item.optString("path", "")
              }
            }
            break
          }
        }
      }
    } finally {
      sseConn.disconnect()
    }
    if (hfRequestSeq.get() != reqId) return null
    val candidates = linkedSetOf<String>()
    if (audioUrl.isNotBlank()) {
      // Fix Gradio 5.12 proxy quirk where /g/gradio_api/file= returns HTML instead of WAV
      candidates.add(audioUrl.replace("/g/gradio_api/file=", "/gradio_api/file="))
      candidates.add(audioUrl)
    }
    if (audioPath.isNotBlank()) {
      candidates.add("$baseUrl/gradio_api/file=$audioPath")
    }
    for (cand in candidates) {
      if (hfRequestSeq.get() != reqId) return null
      try {
        val dlConn = (URL(cand).openConnection() as HttpURLConnection).apply {
          requestMethod = "GET"
          connectTimeout = 8000
          readTimeout = 15000
          setRequestProperty("User-Agent", "ChessMate/2.0")
        }
        val code = dlConn.responseCode
        val bytes = if (code in 200..299) dlConn.inputStream.use { it.readBytes() } else ByteArray(0)
        dlConn.disconnect()
        if (isValidAudioBytes(bytes)) return bytes
      } catch (_: Exception) {}
    }
    return null
  }

  private fun speakLocalTtsDirect(
    text: String,
    rate: Float,
    pitch: Float,
    voiceName: String?,
    coachId: String?,
    interrupt: Boolean,
  ) {
    val chunks = splitIntoSpeechChunks(text)
    if (chunks.isEmpty()) {
      emitTtsEvent("onSpeechDone")
      return
    }
    if (interrupt) stopAllSpeech()
    requestSpeechAudioFocus()
    val chosen = pickBestVoice(voiceName, coachId)
    if (chosen != null) tts?.voice = chosen
    tts?.setSpeechRate(rate.coerceIn(0.6f, 1.6f))
    tts?.setPitch(pitch.coerceIn(0.7f, 1.3f))
    val isFirstFlush = interrupt || !isLocalSpeaking
    if (isFirstFlush) {
      activeUtteranceGroup += 1L
      pendingLocalChunks = 0
    }
    val group = activeUtteranceGroup
    val ts = System.currentTimeMillis()
    chunks.forEachIndexed { idx, chunk ->
      val mode = if (idx == 0 && isFirstFlush) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
      val uid = "coach_${group}_${ts}_$idx"
      if (idx == chunks.lastIndex) lastUtteranceId = uid
      pendingLocalChunks += 1
      tts?.speak(chunk, mode, null, uid)
    }
  }

  private fun playCachedAudioFile(cacheFile: File, rate: Float, reqId: Long? = null) {
    runOnUiThread {
      if (reqId != null && hfRequestSeq.get() != reqId) return@runOnUiThread
      try {
        releaseMediaPlayer()
        pendingLocalChunks = 0
        isLocalSpeaking = false
        try { tts?.stop() } catch (_: Exception) {}
        requestSpeechAudioFocus()
        val player = MediaPlayer().apply {
          setAudioAttributes(
            AudioAttributes.Builder()
              .setUsage(AudioAttributes.USAGE_MEDIA)
              .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
              .build(),
          )
          setDataSource(cacheFile.absolutePath)
          setOnPreparedListener { mp ->
            if (reqId != null && hfRequestSeq.get() != reqId) {
              releaseMediaPlayer()
              return@setOnPreparedListener
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
              try {
                mp.playbackParams = PlaybackParams().setSpeed(rate.coerceIn(0.75f, 1.45f))
              } catch (_: Exception) {}
            }
            emitTtsEvent("onSpeechStart")
            mp.start()
          }
          setOnCompletionListener {
            releaseMediaPlayer()
            abandonSpeechAudioFocus()
            emitTtsEvent("onSpeechDone")
          }
          setOnErrorListener { _, _, _ ->
            releaseMediaPlayer()
            abandonSpeechAudioFocus()
            emitTtsEvent("onSpeechError", "Audio playback failed.")
            true
          }
          prepareAsync()
        }
        mediaPlayer = player
      } catch (e: Exception) {
        emitTtsEvent("onSpeechError", "Playback error: ${e.message}")
      }
    }
  }

  private fun synthesizeAndPlayHfKokoro(
    text: String,
    coachId: String?,
    requestedVoice: String?,
    rate: Float,
    pitch: Float,
    fallbackVoiceName: String?,
  ) {
    val reqId = hfRequestSeq.incrementAndGet()
    val voice = kokoroVoiceForCoach(coachId, requestedVoice)
    val speed = rate.toDouble().coerceIn(0.75, 1.35)
    executor.execute {
      try {
        if (hfRequestSeq.get() != reqId) return@execute
        val hashInput = "hf_kokoro_v1|$voice|$text"
        val digest = MessageDigest.getInstance("SHA-256").digest(hashInput.toByteArray())
        val cacheName = "hf_kokoro_" + digest.take(12).joinToString("") { "%02x".format(it) } + ".wav"
        val cacheFile = File(cacheDir, cacheName)

        if (cacheFile.exists() && cacheFile.length() > 512) {
          val head = ByteArray(16)
          cacheFile.inputStream().use { it.read(head) }
          if (isValidAudioBytes(head + ByteArray(512))) {
            playCachedAudioFile(cacheFile, 1.0f, reqId)
            return@execute
          } else {
            cacheFile.delete()
          }
        }

        // Primary: CPU-hosted Kokoro-82M Space (no ZeroGPU daily limit!)
        // Backup: ZeroGPU Kokoro-82M Space
        var bytes: ByteArray? = null
        val spaces = listOf(
          Pair("https://robinsaiworld-kokoro-tts-cpu.hf.space", "predict"),
          Pair("https://remsky-kokoro-tts-zero.hf.space", "generate_speech_from_ui"),
        )
        for ((baseUrl, apiName) in spaces) {
          if (hfRequestSeq.get() != reqId) return@execute
          try {
            bytes = fetchHfGradioAudio(baseUrl, apiName, text, voice, speed, reqId)
            if (bytes != null && isValidAudioBytes(bytes)) break
          } catch (_: Exception) {}
        }

        if (hfRequestSeq.get() != reqId) return@execute
        if (bytes != null && isValidAudioBytes(bytes)) {
          cacheFile.writeBytes(bytes)
          playCachedAudioFile(cacheFile, 1.0f, reqId)
        } else {
          // Graceful offline/busy fallback so Coach never goes silent
          runOnUiThread {
            if (hfRequestSeq.get() == reqId) {
              speakLocalTtsDirect(text, rate, pitch, fallbackVoiceName, coachId, interrupt = true)
            }
          }
        }
      } catch (_: Exception) {
        if (hfRequestSeq.get() == reqId) {
          runOnUiThread {
            if (hfRequestSeq.get() == reqId) {
              speakLocalTtsDirect(text, rate, pitch, fallbackVoiceName, coachId, interrupt = true)
            }
          }
        }
      }
    }
  }

  private fun synthesizeAndPlayCloud(
    text: String,
    voice: String,
    rate: Float,
    apiKey: String,
    endpoint: String,
  ) {
    executor.execute {
      try {
        val hashInput = "$endpoint|$voice|$text"
        val digest = MessageDigest.getInstance("SHA-256").digest(hashInput.toByteArray())
        val cacheName = "studio_coach_" + digest.take(12).joinToString("") { "%02x".format(it) } + ".wav"
        val cacheFile = File(cacheDir, cacheName)

        if (!cacheFile.exists() || cacheFile.length() < 128) {
          val targetUrl = if (endpoint.isNotBlank()) {
            URL(endpoint)
          } else {
            URL("https://generativelanguage.googleapis.com/v1beta/interactions")
          }
          val conn = (targetUrl.openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 15000
            readTimeout = 30000
            doOutput = true
            setRequestProperty("Content-Type", "application/json")
            if (endpoint.isBlank() && apiKey.isNotBlank()) {
              setRequestProperty("x-goog-api-key", apiKey)
            }
          }

          val body = if (endpoint.isNotBlank()) {
            JSONObject().apply {
              put("text", text)
              put("voice", voice)
              put("style", "Warm, articulate, confident grandmaster chess coach giving clear game commentary")
            }.toString()
          } else {
            JSONObject().apply {
              put("model", "gemini-3.8-flash-lite-tts")
              put(
                "input",
                JSONArray().put(
                  JSONObject().apply {
                    put("type", "text")
                    put("text", text)
                    put(
                      "annotations",
                      JSONArray().put(
                        JSONObject().apply {
                          put("type", "speech_metadata")
                          put("style", "Warm, articulate, confident grandmaster chess coach giving clear game commentary")
                        },
                      ),
                    )
                  },
                ),
              )
              put("response_format", JSONObject().apply { put("type", "audio") })
              put(
                "generation_config",
                JSONObject().apply {
                  put(
                    "speech_config",
                    JSONArray().put(
                      JSONObject().apply {
                        put("language", "en-US")
                        put("voice", voice)
                      },
                    ),
                  )
                },
              )
              put("store", false)
            }.toString()
          }

          OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { writer ->
            writer.write(body)
          }

          val status = conn.responseCode
          val stream = if (status in 200..299) conn.inputStream else conn.errorStream
          val responseText = stream?.bufferedReader()?.use { it.readText() } ?: ""
          conn.disconnect()

          if (status !in 200..299) {
            emitTtsEvent("onSpeechError", "Studio Voice HTTP $status — check your voice endpoint or API key in Voice Coach Settings.")
            return@execute
          }

          val json = JSONObject(responseText)
          val base64Audio = if (json.has("audioBase64")) {
            json.optString("audioBase64")
          } else {
            json.optJSONObject("output_audio")?.optString("data") ?: ""
          }
          if (base64Audio.isBlank()) {
            emitTtsEvent("onSpeechError", "Studio Voice returned empty audio.")
            return@execute
          }

          val bytes = Base64.decode(base64Audio, Base64.DEFAULT)
          cacheFile.writeBytes(bytes)
        }

        runOnUiThread {
          try {
            stopAllSpeech()
            requestSpeechAudioFocus()
            val player = MediaPlayer().apply {
              setAudioAttributes(
                AudioAttributes.Builder()
                  .setUsage(AudioAttributes.USAGE_MEDIA)
                  .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                  .build(),
              )
              setDataSource(cacheFile.absolutePath)
              setOnPreparedListener { mp ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                  try {
                    mp.playbackParams = PlaybackParams().setSpeed(rate.coerceIn(0.75f, 1.5f))
                  } catch (_: Exception) {}
                }
                emitTtsEvent("onSpeechStart")
                mp.start()
              }
              setOnCompletionListener {
                releaseMediaPlayer()
                abandonSpeechAudioFocus()
                emitTtsEvent("onSpeechDone")
              }
              setOnErrorListener { _, _, _ ->
                releaseMediaPlayer()
                abandonSpeechAudioFocus()
                emitTtsEvent("onSpeechError", "Audio playback failed.")
                true
              }
              prepareAsync()
            }
            mediaPlayer = player
          } catch (e: Exception) {
            emitTtsEvent("onSpeechError", "Playback error: ${e.message}")
          }
        }
      } catch (e: Exception) {
        emitTtsEvent("onSpeechError", "Studio Voice failed: ${e.message ?: "network error"}")
      }
    }
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    // Register native hardware-accelerated In-App WebView (supports YouTube embeds & lichess.org/video)
    flutterEngine.platformViewsController.registry.registerViewFactory(
      WEBVIEW_VIEW_TYPE,
      InAppWebViewFactory(this, flutterEngine.dartExecutor.binaryMessenger),
    )

    tts = TextToSpeech(this) { status ->
      if (status == TextToSpeech.SUCCESS) {
        val best = pickBestVoice(null)
        if (best != null) {
          tts?.voice = best
        } else {
          tts?.language = Locale.US
        }
        tts?.setOnUtteranceProgressListener(
          object : UtteranceProgressListener() {
            private fun isCurrentUtterance(utteranceId: String?): Boolean {
              val id = utteranceId ?: return false
              return id.startsWith("coach_${activeUtteranceGroup}_")
            }

            override fun onStart(utteranceId: String?) {
              if (!isCurrentUtterance(utteranceId)) return
              if (!isLocalSpeaking) {
                isLocalSpeaking = true
                emitTtsEvent("onSpeechStart")
              }
            }

            override fun onDone(utteranceId: String?) {
              if (!isCurrentUtterance(utteranceId)) return
              pendingLocalChunks = (pendingLocalChunks - 1).coerceAtLeast(0)
              if (pendingLocalChunks == 0 || utteranceId == lastUtteranceId) {
                pendingLocalChunks = 0
                isLocalSpeaking = false
                abandonSpeechAudioFocus()
                emitTtsEvent("onSpeechDone")
              }
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
              if (!isCurrentUtterance(utteranceId)) return
              pendingLocalChunks = (pendingLocalChunks - 1).coerceAtLeast(0)
              if (pendingLocalChunks == 0) {
                isLocalSpeaking = false
                abandonSpeechAudioFocus()
                emitTtsEvent("onSpeechError", "Voice synthesis interrupted.")
              }
            }

            override fun onError(utteranceId: String?, errorCode: Int) {
              if (!isCurrentUtterance(utteranceId)) return
              pendingLocalChunks = (pendingLocalChunks - 1).coerceAtLeast(0)
              if (pendingLocalChunks == 0) {
                isLocalSpeaking = false
                abandonSpeechAudioFocus()
                emitTtsEvent("onSpeechError", "Voice synthesis error ($errorCode).")
              }
            }
          },
        )
      }
    }

    val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TTS_CHANNEL)
    ttsChannel = channel
    channel.setMethodCallHandler { call, result ->
      when (call.method) {
        "getVoices" -> {
          result.success(listRankedVoices())
        }
        "speak" -> {
          val text = call.argument<String>("text") ?: ""
          val rate = (call.argument<Double>("rate") ?: 1.0).toFloat()
          val pitch = (call.argument<Double>("pitch") ?: 1.0).toFloat()
          val voiceName = call.argument<String>("voiceName")
          val coachId = call.argument<String>("coachId")
          val interrupt = call.argument<Boolean>("interrupt") ?: false
          val chunks = splitIntoSpeechChunks(text)
          if (chunks.isEmpty()) {
            result.success("empty")
            return@setMethodCallHandler
          }
          if (interrupt) {
            stopAllSpeech()
          } else {
            // Never kill an actively playing cloud utterance when non-interrupting local speech arrives.
            val cloudActive = try { mediaPlayer?.isPlaying == true } catch (_: Exception) { false }
            if (cloudActive) {
              result.success("cloud_busy")
              return@setMethodCallHandler
            }
          }
          requestSpeechAudioFocus()
          val chosen = pickBestVoice(voiceName, coachId)
          if (chosen != null) {
            tts?.voice = chosen
          }
          tts?.setSpeechRate(rate.coerceIn(0.6f, 1.6f))
          tts?.setPitch(pitch.coerceIn(0.7f, 1.3f))
          val isFirstFlush = interrupt || !isLocalSpeaking
          if (isFirstFlush) {
            activeUtteranceGroup += 1L
            pendingLocalChunks = 0
          }
          val group = activeUtteranceGroup
          val ts = System.currentTimeMillis()
          chunks.forEachIndexed { idx, chunk ->
            val mode = if (idx == 0 && isFirstFlush) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
            val uid = "coach_${group}_${ts}_$idx"
            if (idx == chunks.lastIndex) lastUtteranceId = uid
            pendingLocalChunks += 1
            tts?.speak(chunk, mode, null, uid)
          }
          result.success(chosen?.name ?: "default")
        }
        "speakHfKokoro" -> {
          val text = call.argument<String>("text") ?: ""
          val coachId = call.argument<String>("coachId")
          val voice = call.argument<String>("voice")
          val rate = (call.argument<Double>("rate") ?: 1.0).toFloat()
          val pitch = (call.argument<Double>("pitch") ?: 1.0).toFloat()
          val fallbackVoiceName = call.argument<String>("fallbackVoiceName")
          if (text.isBlank()) {
            result.success("empty")
          } else {
            stopAllSpeech()
            synthesizeAndPlayHfKokoro(text, coachId, voice, rate, pitch, fallbackVoiceName)
            result.success(true)
          }
        }
        "speakCloud" -> {
          val text = call.argument<String>("text") ?: ""
          val voice = call.argument<String>("voice") ?: "Charon"
          val rate = (call.argument<Double>("rate") ?: 1.0).toFloat()
          val apiKey = call.argument<String>("apiKey") ?: ""
          val endpoint = call.argument<String>("endpoint") ?: ""
          if (apiKey.isBlank() && endpoint.isBlank()) {
            result.error("NO_KEY", "Add your Gemini API key or Studio Voice URL in Voice Coach Settings.", null)
          } else {
            // Stop local TTS immediately so cloud & local voices never collide during synthesis.
            stopAllSpeech()
            synthesizeAndPlayCloud(text, voice, rate, apiKey, endpoint)
            result.success(true)
          }
        }
        "stop" -> {
          val notifyDone = call.argument<Boolean>("notifyDone") ?: false
          stopAllSpeech()
          if (notifyDone) {
            emitTtsEvent("onSpeechDone")
          }
          result.success(null)
        }
        else -> result.notImplemented()
      }
    }

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, GESTURES_CHANNEL).setMethodCallHandler {
      call, result ->
      if (call.method == "setSystemGestureExclusionRects") {
        @Suppress("UNCHECKED_CAST")
        val arguments = call.arguments as List<Map<String, Int>>
        val decodedRects = decodeExclusionRects(arguments)
        ViewCompat.setSystemGestureExclusionRects(window.decorView, decodedRects)
        result.success(null)
      } else {
        result.notImplemented()
      }
    }

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL).setMethodCallHandler {
      call, result ->
      when (call.method) {
        "getTotalRam" -> {
          val totalRamInBytes = getAvailableMemory().totalMem
          val totalRamInMegabytes = (totalRamInBytes / (1024 * 1024)).toInt()
          result.success(totalRamInMegabytes)
        }
        "getDefaultBrowser" -> {
          result.success(getDefaultBrowserInfo())
        }
        else -> result.notImplemented()
      }
    }

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL).setMethodCallHandler {
      call, result ->
      if (call.method == "getInitialPgn") {
        val pgn = initialPgn
        initialPgn = null
        result.success(pgn)
      } else {
        result.notImplemented()
      }
    }

    EventChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_EVENTS_CHANNEL).setStreamHandler(
      object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
          shareEventSink = events
        }

        override fun onCancel(arguments: Any?) {
          shareEventSink = null
        }
      },
    )
  }

  private fun decodeExclusionRects(inputRects: List<Map<String, Int>>): List<Rect> =
    inputRects.mapNotNull { item ->
      val left = item["left"]
      val top = item["top"]
      val right = item["right"]
      val bottom = item["bottom"]
      if (left != null && top != null && right != null && bottom != null) {
        Rect(left, top, right, bottom)
      } else {
        Log.w("RectDecoder", "Skipping malformed rect: $item")
        null
      }
    }

  private fun getAvailableMemory(): ActivityManager.MemoryInfo {
    val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
    return ActivityManager.MemoryInfo().also { memoryInfo ->
      activityManager.getMemoryInfo(memoryInfo)
    }
  }

  private fun getDefaultBrowserInfo(): Map<String, String?>? {
    return try {
      val pm = packageManager
      val browserIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://lichess.org"))
      val resolveInfo = pm.resolveActivity(browserIntent, PackageManager.MATCH_DEFAULT_ONLY)
      val pkg = resolveInfo?.activityInfo?.packageName ?: return null
      val version = try {
        pm.getPackageInfo(pkg, 0).versionName
      } catch (_: Exception) {
        null
      }
      mapOf("package" to pkg, "version" to version)
    } catch (_: Exception) {
      null
    }
  }
}

private class InAppWebViewFactory(
  private val activity: MainActivity,
  private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
  override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
    @Suppress("UNCHECKED_CAST")
    val params = args as? Map<String, Any?> ?: emptyMap()
    return InAppPlatformWebView(activity, context, messenger, viewId, params)
  }
}

private class InAppPlatformWebView(
  private val activity: MainActivity,
  context: Context,
  messenger: BinaryMessenger,
  viewId: Int,
  params: Map<String, Any?>,
) : PlatformView {
  private val channel = MethodChannel(messenger, "mobile.lichess.org/webview_$viewId")
  private val webView: WebView = WebView(context)

  init {
    webView.setBackgroundColor(Color.parseColor("#161512"))
    CookieManager.getInstance().setAcceptCookie(true)
    CookieManager.getInstance().setAcceptThirdPartyCookies(webView, true)

    webView.settings.apply {
      javaScriptEnabled = true
      domStorageEnabled = true
      databaseEnabled = true
      mediaPlaybackRequiresUserGesture = false
      loadWithOverviewMode = true
      useWideViewPort = true
      javaScriptCanOpenWindowsAutomatically = true
      mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
      cacheMode = WebSettings.LOAD_DEFAULT
      setSupportMultipleWindows(false)
      userAgentString = userAgentString.replace("; wv", "")
    }

    webView.webChromeClient = object : WebChromeClient() {
      override fun onProgressChanged(view: WebView?, newProgress: Int) {
        channel.invokeMethod("onProgress", newProgress)
      }

      override fun onShowCustomView(view: View?, callback: CustomViewCallback?) {
        if (view != null && callback != null) {
          activity.showFullscreenVideo(view, callback)
        }
      }

      override fun onHideCustomView() {
        activity.hideFullscreenVideo()
      }
    }

    webView.webViewClient = object : WebViewClient() {
      override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
        val url = request?.url?.toString() ?: return false
        return if (url.startsWith("http://") || url.startsWith("https://")) {
          // Keep every page & video strictly INSIDE the app!
          false
        } else {
          true
        }
      }

      override fun onPageFinished(view: WebView?, url: String?) {
        channel.invokeMethod(
          "onPageFinished",
          mapOf(
            "url" to (url ?: ""),
            "title" to (view?.title ?: ""),
            "canGoBack" to (view?.canGoBack() ?: false),
            "canGoForward" to (view?.canGoForward() ?: false),
          ),
        )
      }

      override fun onReceivedError(
        view: WebView?,
        request: WebResourceRequest?,
        error: WebResourceError?,
      ) {
        if (request?.isForMainFrame == true) {
          channel.invokeMethod("onError", error?.description?.toString() ?: "Failed to load page")
        }
      }
    }

    channel.setMethodCallHandler { call, result ->
      when (call.method) {
        "loadUrl" -> {
          val url = call.argument<String>("url") ?: ""
          if (url.isNotBlank()) webView.loadUrl(url)
          result.success(null)
        }
        "reload" -> {
          webView.reload()
          result.success(null)
        }
        "goBack" -> {
          if (webView.canGoBack()) webView.goBack()
          result.success(webView.canGoBack())
        }
        "goForward" -> {
          if (webView.canGoForward()) webView.goForward()
          result.success(webView.canGoForward())
        }
        else -> result.notImplemented()
      }
    }

    val initialUrl = params["url"] as? String ?: ""
    val initialHtml = params["html"] as? String ?: ""
    if (initialHtml.isNotBlank()) {
      val baseUrl = params["baseUrl"] as? String ?: "https://www.youtube-nocookie.com"
      webView.loadDataWithBaseURL(baseUrl, initialHtml, "text/html", "UTF-8", null)
    } else if (initialUrl.isNotBlank()) {
      webView.loadUrl(initialUrl)
    }
  }

  override fun getView(): View = webView

  override fun dispose() {
    activity.hideFullscreenVideo()
    webView.stopLoading()
    webView.loadUrl("about:blank")
    webView.onPause()
    webView.destroy()
  }
}
