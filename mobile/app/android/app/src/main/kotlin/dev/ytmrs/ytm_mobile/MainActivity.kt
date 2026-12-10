package dev.ytmrs.ytm_mobile

// AudioServiceActivity lets audio_service share this activity's FlutterEngine.
// A plain FlutterActivity would make the service spawn a second engine and run
// main() again, which used to duplicate the Rust worker.
import com.ryanheise.audioservice.AudioServiceActivity

class MainActivity : AudioServiceActivity()
