part of 'addons.dart';

// Torrent file picker panel (choose a file inside a torrent).

class StremioTorrentFilePickerPanel extends StatefulWidget {
  const StremioTorrentFilePickerPanel({
    required this.offer,
    this.downloadMode = false,
    required this.onBack,
    required this.onClose,
    required this.onSelected,
  });

  final StremioStreamOffer offer;
  final bool downloadMode;

  final VoidCallback onBack;
  final VoidCallback onClose;
  final ValueChanged<StremioTorrentPlaybackSource> onSelected;

  @override
  State<StremioTorrentFilePickerPanel> createState() =>
      _StremioTorrentFilePickerPanelState();
}

class _StremioTorrentFilePickerPanelState
    extends State<StremioTorrentFilePickerPanel> {
  StremioTorrentFileCatalog? _catalog;
  Object? _error;
  bool _loading = true;
  int? _checkingFileIndex;
  int? _pendingFileIndex;
  String? _availabilityMessage;
  bool _allowPlayAnyway = false;
  String? _warmedUrl;
  final Map<String, String?> _filters = {};

  @override
  void initState() {
    super.initState();
    unawaited(_loadFiles());
  }

  Future<void> _loadFiles() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final catalog = await StremioTorrentServer.listFiles(widget.offer);
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _loading = false;
      });
      final hintedIndex = widget.offer.fileIdx;
      final suggestedFile = hintedIndex == null || hintedIndex < 0
          ? catalog.files.length == 1
                ? catalog.files.single
                : null
          : catalog.files
                .where((file) => file.index == hintedIndex)
                .firstOrNull;
      if (suggestedFile != null) {
        final url = _streamUrl(suggestedFile);
        if (_warmedUrl != url) {
          _warmedUrl = url;
          StremioTorrentServer.warmFirstPiece(url);
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  String _streamUrl(StremioTorrentFile file) => StremioTorrentServer.streamUrl(
    widget.offer,
    baseUrl: _catalog!.baseUrl,
    fileIndex: file.index,
  );

  StremioTorrentPlaybackSource _playbackSource(StremioTorrentFile file) {
    final hash = widget.offer.infoHash!.trim().toLowerCase();
    final statsUrl = Uri.parse(_catalog!.baseUrl)
        .resolve('/$hash/${file.index}/stats.json')
        .toString();
    return StremioTorrentPlaybackSource(
      url: _streamUrl(file),
      statsUrl: statsUrl,
      fileName: file.name,
      fileSize: file.length,
      videoHash: widget.offer.videoHash,
      infoHash: hash,
      fileIndex: file.index,
      trackers: StremioTorrentServer._trackers(widget.offer),
    );
  }

  Future<void> _checkAndPlay(StremioTorrentFile file) async {
    if (_checkingFileIndex != null || _catalog == null) return;
    setState(() {
      _checkingFileIndex = file.index;
      _pendingFileIndex = null;
      _availabilityMessage = 'Checking file availability…';
      _allowPlayAnyway = false;
    });
    final url = _streamUrl(file);
    if (_warmedUrl != url) {
      _warmedUrl = url;
      StremioTorrentServer.warmFirstPiece(url);
    }
    try {
      final response = await http
          .head(Uri.parse(url))
          .timeout(const Duration(seconds: 25));
      if (!mounted) return;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        setState(() {
          _checkingFileIndex = null;
          _pendingFileIndex = file.index;
          _availabilityMessage =
              'This file is not available right now (HTTP ${response.statusCode}). Choose another file or retry.';
          _allowPlayAnyway = false;
        });
        return;
      }

      final facts = TorrentReleaseFacts.fromText(
        '${file.name}\n${widget.offer.name}\n${widget.offer.description}',
      );
      final noReportedPeers =
          (facts.seeders == 0) &&
          _catalog!.connectedPeers == 0 &&
          _catalog!.swarmSize == 0;
      if (noReportedPeers) {
        setState(() {
          _checkingFileIndex = null;
          _pendingFileIndex = file.index;
          _availabilityMessage = 'The file exists in this torrent, but no peers are currently reported. You can still try playing it.';
          _allowPlayAnyway = true;
        });
        return;
      }
      widget.onSelected(_playbackSource(file));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _checkingFileIndex = null;
        _pendingFileIndex = file.index;
        _availabilityMessage =
            'This file could not be reached right now. Choose another file or retry.\n$error';
        _allowPlayAnyway = false;
      });
    }
  }

  void _playAnyway(StremioTorrentFile file) {
    widget.onSelected(_playbackSource(file));
  }

  String? _filterValue(TorrentReleaseFacts facts, String category) {
    switch (category) {
      case 'Resolution':
        return facts.resolution;
      case 'Source':
        return facts.source;
      case 'Codec':
        return facts.codec;
      case 'HDR':
        return facts.hdr;
      case 'Audio':
        return facts.audio;
      case 'Availability':
        return facts.seeders != null
            ? facts.seeders! > 0
                  ? 'Peers available'
                  : 'No peers reported'
            : _catalog!.connectedPeers > 0
            ? 'Peers available'
            : 'Unknown';
      default:
        return null;
    }
  }

  TorrentReleaseFacts _factsFor(StremioTorrentFile file) =>
      TorrentReleaseFacts.fromText(
        '${file.name}\n${widget.offer.name}\n${widget.offer.description}',
      );

  List<StremioTorrentFile> get _visibleFiles {
    final files = _catalog?.files ?? const <StremioTorrentFile>[];
    return files.where((file) {
      final facts = _factsFor(file);
      for (final entry in _filters.entries) {
        final selected = entry.value;
        if (selected != null && _filterValue(facts, entry.key) != selected) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Widget _filterBar() {
    const categories = [
      'Resolution',
      'Source',
      'Codec',
      'HDR',
      'Audio',
      'Availability',
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final category = categories[index];
          final options = _catalog!.files
              .map((file) => _filterValue(_factsFor(file), category))
              .whereType<String>()
              .toSet()
              .toList();
          if (category == 'Availability' && options.isEmpty) {
            options.add('Unknown');
          }
          final selected = _filters[category];
          return BouncyButton(
            scaleFactor: .97,
            onTap: () {
              unawaited(
                showHeldContextMenu<String>(
                  context,
                  belowAnchor: true,
                  items: [
                    SpringMenuItem(
                      '',
                      'All $category',
                      selected == null
                          ? HarborIcons.check_rounded
                          : HarborIcons.filter_alt_outlined,
                      accent: selected == null,
                    ),
                    for (final value in options)
                      SpringMenuItem(
                        value,
                        value,
                        selected == value
                            ? HarborIcons.check_rounded
                            : HarborIcons.filter_alt_outlined,
                        accent: selected == value,
                      ),
                  ],
                ).then((value) {
                  if (value == null) return;
                  setState(() {
                    _filters[category] = value.isEmpty ? null : value;
                  });
                }),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .045),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: .1)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    selected ?? category,
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                  const SizedBox(width: 4),
                  const HarborIcon(HarborIcons.expand_more_rounded, size: 15),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _availabilityBanner() {
    final connected = _catalog!.connectedPeers > 0;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: (connected ? Colors.greenAccent : Colors.amberAccent).withValues(
          alpha: .07,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (connected ? Colors.greenAccent : Colors.amberAccent)
              .withValues(alpha: .18),
        ),
      ),
      child: Row(
        children: [
          HarborIcon(
            connected
                ? HarborIcons.wifi_tethering_rounded
                : HarborIcons.sync_rounded,
            color: connected ? Colors.greenAccent : Colors.amberAccent,
            size: 18,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              _catalog!.availabilityText,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ),
          if (_catalog!.swarmSize > 0)
            Text(
              'Swarm ${_catalog!.swarmSize}',
              style: const TextStyle(color: Colors.white38, fontSize: 10),
            ),
        ],
      ),
    );
  }

  Widget _fileCard(StremioTorrentFile file) {
    final facts = _factsFor(file);
    final isChecking = _checkingFileIndex == file.index;
    final isPending = _pendingFileIndex == file.index;
    final peerText = facts.seeders == null
        ? _catalog!.availabilityText
        : '${facts.seeders} seeders';
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BouncyButton(
            onTap: _checkingFileIndex == null
                ? () {
                    if (widget.downloadMode) {
                      widget.onSelected(_playbackSource(file));
                    } else {
                      _checkAndPlay(file);
                    }
                  }
                : () {},
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .035),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isPending
                      ? Colors.amberAccent.withValues(alpha: .3)
                      : Colors.white.withValues(alpha: .08),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: violetColor.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: HarborIcon(
                      HarborIcons.hub_rounded,
                      color: violetColor,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.offer.addonName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              facts.resolution ?? 'Torrent',
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          file.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 9,
                          runSpacing: 4,
                          children: [
                            _fileFact(
                              HarborIcons.storage_rounded,
                              file.formattedSize,
                            ),
                            _fileFact(HarborIcons.people_alt_rounded, peerText),
                            if (facts.languages != null)
                              _fileFact(
                                HarborIcons.language_rounded,
                                facts.languages!,
                              ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        HarborTextBadgeStrip(
                          text: '${file.name} ${facts.badges.join(' ')}',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 9),
                  if (isChecking)
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: cyanColor,
                      ),
                    )
                  else
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: cyanColor,
                        shape: BoxShape.circle,
                      ),
                      child: HarborIcon(
                        widget.downloadMode
                            ? HarborIcons.download_rounded
                            : HarborIcons.play_arrow_rounded,
                        color: backgroundColor,
                        size: 25,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (isChecking || isPending)
            Padding(
              padding: const EdgeInsets.only(top: 7, left: 6, right: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HarborIcon(
                        isChecking
                            ? HarborIcons.sync_rounded
                            : _allowPlayAnyway
                            ? HarborIcons.info_outline_rounded
                            : HarborIcons.error_outline_rounded,
                        size: 15,
                        color: isChecking
                            ? cyanColor
                            : _allowPlayAnyway
                            ? Colors.amberAccent
                            : Colors.orangeAccent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _availabilityMessage ?? '',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isPending) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _allowPlayAnyway
                            ? () => _playAnyway(file)
                            : () => _checkAndPlay(file),
                        icon: HarborIcon(
                          _allowPlayAnyway
                              ? HarborIcons.play_arrow_rounded
                              : HarborIcons.refresh_rounded,
                          size: 16,
                        ),
                        label: Text(
                          _allowPlayAnyway ? 'Play anyway' : 'Try again',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _fileFact(String icon, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      HarborIcon(icon, color: Colors.white38, size: 12),
      const SizedBox(width: 4),
      Text(value, style: const TextStyle(color: Colors.white54, fontSize: 10)),
    ],
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
        child: Row(
          children: [
            IconButton(
              onPressed: widget.onBack,
              tooltip: 'Back to sources',
              icon: const HarborIcon(HarborIcons.arrow_back_rounded),
            ),
            HarborIcon(HarborIcons.video_library_outlined, color: cyanColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Choose a file',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    widget.offer.displayTitle.isNotEmpty
                        ? widget.offer.displayTitle
                        : widget.offer.addonName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: widget.onClose,
              icon: const HarborIcon(
                HarborIcons.close_rounded,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
      const Divider(height: 1, color: Colors.white12),
      Expanded(
        child: _loading
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: cyanColor),
                    SizedBox(height: 14),
                    Text(
                      'Loading files from torrent…',
                      style: TextStyle(color: Colors.white60),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Waiting for torrent metadata…',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ],
                ),
              )
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(26),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const HarborIcon(
                        HarborIcons.error_outline_rounded,
                        color: Colors.white38,
                        size: 32,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Could not load torrent files.\n$_error',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: _loadFiles,
                        icon: const HarborIcon(HarborIcons.refresh_rounded),
                        label: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  _availabilityBanner(),
                  _filterBar(),
                  const SizedBox(height: 8),
                  if (_visibleFiles.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No torrent files match these filters.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54),
                      ),
                    )
                  else
                    ..._visibleFiles.map(_fileCard),
                ],
              ),
      ),
    ],
  );
}
