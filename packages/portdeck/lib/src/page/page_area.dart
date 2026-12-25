/// The area beside the menu, and the narrow line above it.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../loader/built_in.dart';
import '../loader/loader.dart';
import '../theme/portal_theme.dart';
import 'pages.dart';
import 'settings.dart';

/// Keeps the place for the view of the current portlet, and draws what is there without one.
class PageArea extends StatefulWidget {
  const PageArea({super.key, required this.pages, required this.portlets, required this.theme});
  final Pages pages;
  final Portlets portlets;
  final PortalTheme theme;

  @override
  State<PageArea> createState() => _PageAreaState();
}

class _PageAreaState extends State<PageArea> {
  void _place() {
    if (!mounted) return;
    final box = context.findRenderObject()! as RenderBox;
    widget.pages.area = box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _place());
      return ListenableBuilder(
        listenable: widget.pages,
        builder: (context, _) => Stack(
          fit: StackFit.expand,
          children: [
            if (!widget.pages.showsSettings) _below(context),
            BuiltInViews(portlets: widget.portlets.builtIn),
            if (widget.pages.showsSettings)
              PortalSettings(pages: widget.pages, portlets: widget.portlets, theme: widget.theme),
          ],
        ),
      );
    },
  );

  /// What the view of the portlet covers once it is there.
  Widget _below(BuildContext context) {
    final portlet = widget.pages.current;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: switch (portlet?.state.value) {
          null || PortletState.running => const SizedBox(),
          PortletState.notStarted || PortletState.starting => Semantics(
            label: '${portlet!.manifest.name} starts',
            child: const CircularProgressIndicator(),
          ),
          PortletState.failed => Text(
            '${portlet!.manifest.name} cannot be shown: ${portlet.failure}',
            textAlign: TextAlign.center,
          ),
        },
      ),
    );
  }
}

/// What the person should know, between title and page, since the page would hide it anywhere else.
class NoticeLine extends StatelessWidget {
  const NoticeLine({super.key, required this.pages});
  final Pages pages;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: pages,
    builder: (context, _) => pages.notice == null
        ? const SizedBox()
        : Material(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Expanded(child: Semantics(liveRegion: true, child: Text(pages.notice!))),
                IconButton(icon: const Icon(Icons.close), tooltip: 'Close', onPressed: () => pages.notice = null),
              ],
            ),
          ),
  );
}

/// The title of the page, and at the right settings and help, at the same place for every portlet.
class TitleLine extends StatelessWidget {
  const TitleLine({super.key, required this.pages, this.leading = const []});
  final Pages pages;

  /// What stands before the title.
  final List<Widget> leading;

  static const height = 44.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ListenableBuilder(
      listenable: pages,
      builder: (context, _) {
        final help = pages.kind == ViewKind.help && !pages.showsSettings;
        return Row(
          children: [
            ...leading,
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  pages.title,
                  style: Theme.of(context).textTheme.titleMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.help_outline),
              tooltip: help ? 'Back to the page' : 'Help',
              isSelected: help,
              onPressed: pages.current?.manifest.hasHelp ?? false ? pages.toggleHelp : null,
            ),
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: pages.showsSettings ? 'Back to the page' : 'Settings',
              isSelected: pages.showsSettings,
              onPressed: pages.toggleSettings,
            ),
            const SizedBox(width: 4),
          ],
        );
      },
    ),
  );
}
