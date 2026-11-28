package com.example.smartwatch_app

import android.app.Application

/** Menyiapkan engine Flutter sejak proses dimulai agar logika BLE tidak bergantung pada UI. */
class S11Application : Application() {
    override fun onCreate() {
        super.onCreate()
        S11Engine.ensure(this)
    }
}
