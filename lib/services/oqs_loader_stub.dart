class OqsLoader {
  static String getExecutableDir() => '';

  static void initialize({
    String? libraryPath,
    String? releaseArchiveRoot,
    List<String> extraSearchPaths = const [],
  }) {
    // Native liboqs is not loaded on Web.
  }
}
