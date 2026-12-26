package org.aibproject.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import org.aibproject.android.app.AibRootApp
import org.aibproject.android.app.AppContainer

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val container = AppContainer.getProduction(applicationContext)
        setContent {
            AibRootApp(container = container)
        }
    }
}
