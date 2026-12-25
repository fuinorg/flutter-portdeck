/// The settings of the portal.
library;

import 'package:flutter/material.dart';
import 'package:portdeck_api/portdeck_api.dart';

import '../definition/definition.dart';
import '../loader/loader.dart';
import '../theme/portal_theme.dart';
import 'pages.dart';

/// Which version of the app runs, its look, and for each portlet its own settings and its version. The look is not kept after the app ends.
class PortalSettings extends StatefulWidget {
  const PortalSettings({super.key, required this.pages, required this.portlets, required this.theme});
  final Pages pages;
  final Portlets portlets;
  final PortalTheme theme;

  @override
  State<PortalSettings> createState() => _PortalSettingsState();
}

class _PortalSettingsState extends State<PortalSettings> {
  static const _smallest = 0.8, _largest = 2.0;

  @override
  Widget build(BuildContext context) {
    final PortalSettings(:pages, :portlets, :theme) = widget;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
    return ListView(
      children: [
        ListTile(title: Text(pages.app.name), subtitle: Text('Version ${pages.app.version}')),
        heading('Look'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<AppBrightness>(
              segments: const [
                ButtonSegment(value: AppBrightness.system, label: Text('System')),
                ButtonSegment(value: AppBrightness.light, label: Text('Light')),
                ButtonSegment(value: AppBrightness.dark, label: Text('Dark')),
              ],
              selected: {theme.brightness},
              onSelectionChanged: (chosen) => setState(() => theme.brightness = chosen.single),
            ),
          ),
        ),
        ListTile(
          title: const Text('Size of text'),
          subtitle: Slider(
            min: _smallest,
            max: _largest,
            divisions: 12,
            label: '${(theme.textSize * 100).round()} %',
            value: theme.textSize.clamp(_smallest, _largest),
            onChanged: (size) => setState(() => theme.textSize = size),
          ),
        ),
        heading('Portlets'),
        for (final each in portlets.all) _portlet(each),
        for (final each in portlets.leftOut)
          ListTile(
            title: Text(each.manifest == null ? each.folder.path : '${each.manifest!.name} ${each.manifest!.version}'),
            subtitle: Text('Not used: ${each.reasons.join('; ')}'),
          ),
      ],
    );
  }

  Widget _portlet(Portlet portlet) {
    final PortalSettings(:portlets, :pages) = widget;
    final id = portlet.id;
    final next = portlets.nextVersion(id), before = portlets.versionBefore(id), newest = portlets.newestVersion(id);
    return ListTile(
      title: Text('${portlet.manifest.name} ${portlet.manifest.version}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (portlet.failure case final why?) Text('Failed: $why'),
          if (next != null) Text('Version $next runs from the next start of the app on.'),
          Wrap(
            spacing: 8,
            children: [
              if (portlet.manifest.hasSettings)
                TextButton(
                  onPressed: () => pages.open(portlet, kind: ViewKind.settings),
                  child: const Text('Settings'),
                ),
              if (next == null && before != null)
                TextButton(
                  onPressed: () => setState(() => portlets.goBack(id)),
                  child: Text('Go back to version $before'),
                ),
              if (next == null && newest != null)
                TextButton(onPressed: () => setState(() => portlets.useNewest(id)), child: Text('Use version $newest')),
              if (next != null && newest == null)
                TextButton(
                  onPressed: () => setState(() => portlets.useNewest(id)),
                  child: Text('Stay with version ${portlet.manifest.version}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
