import 'package:dev_icons/dev_icons.dart';
import 'package:flutter/widgets.dart';

/// Real devicon logos (the dev_icons package) for supported languages and
/// frameworks. One source of truth shared by the file tree (FsIcon) and the
/// editor titlebar, so "what language is this" reads identically everywhere.
///
/// Returns null when there is no fitting logo — callers fall back to the
/// Iconsax glyph.
IconData? languageIcon(String extOrName) {
  switch (extOrName.toLowerCase()) {
    // languages
    case 'dart':
      return DevIcons.dartPlain;
    case 'py':
    case 'pyw':
    case 'pyi':
      return DevIcons.pythonPlain;
    case 'rb':
      return DevIcons.rubyPlain;
    case 'rs':
      return DevIcons.rustPlain;
    case 'go':
      return DevIcons.goPlain;
    case 'java':
      return DevIcons.javaPlain;
    case 'kt':
    case 'kts':
      return DevIcons.kotlinPlain;
    case 'swift':
      return DevIcons.swiftPlain;
    case 'php':
      return DevIcons.phpPlain;
    case 'c':
    case 'h':
      return DevIcons.cPlain;
    case 'cpp':
    case 'cc':
    case 'cxx':
    case 'hpp':
      return DevIcons.cplusplusPlain;
    case 'cs':
      return DevIcons.csharpPlain;
    case 'lua':
      return DevIcons.luaPlain;
    case 'r':
      return DevIcons.rOriginal;
    case 'pl':
    case 'pm':
      return DevIcons.perlPlain;
    case 'scala':
    case 'sc':
      return DevIcons.scalaPlain;
    case 'hs':
      return DevIcons.haskellPlain;
    case 'ex':
    case 'exs':
      return DevIcons.elixirPlain;
    case 'clj':
    case 'cljs':
      return DevIcons.clojureLine;
    case 'ml':
      return DevIcons.ocamlPlain;
    case 'jl':
      return DevIcons.juliaPlain;
    case 'dart (flutter)':
      return DevIcons.flutterPlain;
    case 'coffee':
      return DevIcons.coffeescriptOriginal;

    // web — the markup trio that started this
    case 'html':
    case 'htm':
    case 'xhtml':
      return DevIcons.html5Plain;
    case 'css':
      return DevIcons.css3Plain;
    case 'scss':
    case 'sass':
      return DevIcons.sassOriginal;
    case 'less':
      return DevIcons.lessPlainWordmark;
    case 'js':
    case 'mjs':
    case 'cjs':
      return DevIcons.javascriptPlain;
    case 'jsx':
      return DevIcons.reactOriginal;
    case 'ts':
    case 'tsx':
      return DevIcons.typescriptPlain;

    // frameworks / their single-file components and configs
    case 'vue':
      return DevIcons.vuejsPlain;
    case 'svelte':
      return null; // no glyph in dev_icons 1.0.0 — Iconsax fallback
    case 'astro':
      return null; // same
    case 'dart (pub)':
      return DevIcons.dartPlain;
    case 'gradle':
      return DevIcons.gradlePlain;
    case 'gemfile':
    case 'rakefile':
      return DevIcons.rubyPlain;
    case 'vue.config':
      return DevIcons.vuejsPlain;
    case 'nginx.conf':
    case 'nginx':
      return DevIcons.nginxOriginal;

    // data / config
    case 'sql':
    case 'mysql':
      return DevIcons.mysqlPlain;
    case 'graphql':
    case 'gql':
      return DevIcons.graphqlPlain;
    case 'dockerfile':
      return DevIcons.dockerPlain;
    case 'sh':
    case 'bash':
    case 'zsh':
      return DevIcons.bashPlain;
    case 'markdown':
    case 'md':
      return null; // no markdown glyph — Iconsax text fallback

    default:
      return null;
  }
}

/// Framework logo for well-known config/package filenames — the file tree
/// shows these constantly (package.json, webpack.config.js, …).
IconData? frameworkIconForFile(String name) {
  switch (name.toLowerCase()) {
    case 'package.json':
    case 'package-lock.json':
    case 'npm-shrinkwrap.json':
      return DevIcons.npmOriginalWordmark;
    case 'yarn.lock':
      return DevIcons.yarnPlain;
    case 'pnpm-lock.yaml':
      return null;
    case 'webpack.config.js':
    case 'webpack.config.ts':
      return DevIcons.webpackPlain;
    case 'vite.config.js':
    case 'vite.config.ts':
      return null;
    case 'next.config.js':
    case 'next.config.mjs':
    case 'next.config.ts':
      return DevIcons.nextjsLine;
    case 'nest-cli.json':
    case 'nestconfig.json':
      return DevIcons.nestjsPlainWordmark;
    case 'nuxt.config.js':
    case 'nuxt.config.ts':
      return DevIcons.vuejsPlain; // Nuxt has no glyph in dev_icons 1.0.0
    case 'angular.json':
      return DevIcons.angularjsPlain;
    case 'gatsby-config.js':
    case 'gatsby-config.ts':
      return DevIcons.gatsbyPlain;
    case 'gatsby-node.js':
      return DevIcons.gatsbyPlain;
    case 'rollup.config.js':
    case 'rollup.config.ts':
      return null;
    case 'jest.config.js':
    case 'jest.config.ts':
    case 'jest.config.mjs':
      return DevIcons.jestPlain;
    case 'tailwind.config.js':
    case 'tailwind.config.ts':
    case 'tailwind.config.cjs':
      return DevIcons.tailwindcssPlain;
    case 'postcss.config.js':
    case 'postcss.config.cjs':
      return null;
    case 'vuetify.config.js':
      return DevIcons.vuejsPlain;
    case 'composer.json':
      return DevIcons.composerLineWordmark;
    case 'symfony.lock':
      return null;
    case 'capacitor.config.json':
    case 'capacitor.config.ts':
      return null;
    case 'ionic.config.json':
      return DevIcons.ionicOriginal;
    case 'electron-builder.yml':
    case 'electron.config.js':
      return DevIcons.electronOriginal;
    case 'firebase.json':
    case 'firebaserc':
      return DevIcons.firebasePlain;
    case 'appwrite.config.json':
    case 'appwrite.json':
      return DevIcons.appwritePlain;
    case 'docker-compose.yml':
    case 'docker-compose.yaml':
    case 'dockerfile':
      return DevIcons.dockerPlain;
    case 'docker-compose.prod.yml':
      return DevIcons.dockerPlain;
    case 'flutter': // pubspec of a Flutter package
      return DevIcons.flutterPlain;
    case 'pubspec.yaml':
    case 'pubspec.lock':
      return DevIcons.flutterPlain;
    case 'requirements.txt':
    case 'pipfile':
    case 'pyproject.toml':
      return DevIcons.pythonPlain;
    case 'gemfile.lock':
      return DevIcons.rubyPlain;
    case 'cargo.toml':
    case 'cargo.lock':
      return DevIcons.rustPlain;
    case 'go.mod':
    case 'go.sum':
      return DevIcons.goPlain;
    case 'pom.xml':
      return DevIcons.javaPlain;
    case 'build.gradle':
    case 'build.gradle.kts':
    case 'settings.gradle':
      return DevIcons.gradlePlain;
    case 'mix.exs':
      return DevIcons.elixirPlain;
    case 'procfile':
      return null;
    case 'travis.yml':
    case 'travis.yaml':
      return null;
    case 'jenkinsfile':
      return DevIcons.jenkinsLine;
    case 'readme.md':
      return null;
    case 'license':
    case 'licence':
      return null;
    case 'makefile':
      return DevIcons.bashPlain;
    case 'cmakelists.txt':
      return null;
    case 'deno.json':
    case 'deno.lock':
      return null;
    case 'bun.lockb':
    case 'bunfig.toml':
      return null;
    case 'turbo.json':
      return null;
    case 'astro.config.mjs':
    case 'astro.config.js':
    case 'astro.config.ts':
      return null;
    case 'svelte.config.js':
      return null;
    case 'nuxt.config.mjs':
      return DevIcons.vuejsPlain;
    default:
      return null;
  }
}

/// The color each devicon ecosystem logo carries on its own (used when the
/// surrounding UI does not tint it).
const Color kDevIconDefaultColor = Color(0xFF607B96);
