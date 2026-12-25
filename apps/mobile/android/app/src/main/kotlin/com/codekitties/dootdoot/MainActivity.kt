package com.codekitties.dootdoot

import android.os.Bundle
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Backward-compatible edge-to-edge. Android 15+ already enforces this
        // when targeting SDK 35+; older devices need the explicit call.
        WindowCompat.enableEdgeToEdge(window)
    }
}
