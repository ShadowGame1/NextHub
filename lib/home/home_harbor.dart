part of 'home.dart';

// Harbor home rails: data loading and change listeners.
extension _HomeHarborSync on _NextHubHomeState {
  Future<void> _loadHarborHomeData() async {
    if (_harborDataLoading) return;
    _harborDataLoading = true;
    final rails = await loadTraktHomeRails();
    final specs = await HarborAddonRows.instance.load();
    if (!mounted) return;
    setState(() {
      _traktRails = rails;
      _addonRowSpecs = specs;
      _harborDataLoading = false;
    });
  }

  void _onTmdbApiKeyChanged() {
    if (!mounted) return;
    setState(() => isLoadingHome = true);
    _fetchHomeData();
  }

  void _onLibraryTabRequest() {
    final tab = libraryTabRequestNotifier.value;
    if (tab == null || !mounted) return;
    libraryTabRequestNotifier.value = null;
    setState(() => _libraryTab = tab);
  }

  void _onWatchProgressChanged() {
    if (mounted) setState(() {});
  }

  void _onFavoritesChanged() {
    if (mounted && selectedTab == 3 && _libraryTab == 'favorites') {
      setState(() {});
    }
  }

  void _onMediaDisplayPreferencesChanged() {
    if (mounted) setState(() {});
  }

  void _onHarborDataChanged() {
    if (mounted) setState(() {});
  }

  void _onAppUpdateChanged() {
    if (mounted && selectedTab == 0) setState(() {});
    _showAvailableUpdateIfNeeded();
  }
}
