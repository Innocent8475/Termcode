package com.example.termcode

// ============================================================================
// TOMBSTONE — intentionally EMPTY. This file is dead and must stay dead.
//
// v17's notification + wakelock code was first written HERE, in the wrong
// package. The app's real namespace is com.termcode.beta (android/app/
// build.gradle.kts: namespace = "com.termcode.beta"), so AGP generates the
// resource class as com.termcode.beta.R. A source file in com.example.
// termcode has NO R class in scope — CI run #15 died with
// "Unresolved reference 'R'" (lines 234/242/250/251 of the file that used
// to live here) and the follow-on "setContentIntent" noise. It was also
// dead code: the manifest's ".MainActivity" resolves against the
// com.termcode.beta namespace, so nothing in this package ever ran.
//
// The live implementation is here:
//   android/app/src/main/kotlin/com/termcode/beta/MainActivity.kt
//
// WHY THIS FILE STILL EXISTS: zip/git overlays add and overwrite files but
// never delete files already in your repo. If this tombstone were omitted,
// the stale broken copy from the v6 era would silently survive the next
// update and break the build again (exactly what happened between runs #14
// and #15). Shipping this empty file OVERWRITES that stale copy — the
// failure mode is healed by the update itself. It contains no classes, so
// it compiles to nothing and cannot break any build. If someone pastes the
// notification implementation back into this package, the same
// "Unresolved reference 'R'" fires loudly, pointing at the wrong package.
//
// TO REMOVE IT PERMANENTLY (then it can never come back), run once in your
// repo root:
//   git rm android/app/src/main/kotlin/com/example/termcode/MainActivity.kt
//   git commit -m "drop dead v6 MainActivity (superseded by com.termcode.beta)"
// git tracks the deletion, so no later zip overlay resurrects it.
// ============================================================================
