/// The portal: the frame that shows independent portlets in one window.
library;

export 'package:portdeck_api/checking.dart' show Checked, Problem;

export 'src/definition/definition.dart'
    show AppBrightness, AppDefinition, BuiltIn, Control, PortletActions, ToolbarEntry;
export 'src/events/events.dart' show Events;
export 'src/inbox/inbox.dart' show inbox, inboxId;
export 'src/loader/loader.dart';
export 'src/menu/menu_view.dart' show MenuView;
export 'src/menu/portal_menu.dart' show ItemRow, LineRow, MenuNode, MenuRow, PortalMenu, StatusRow;
export 'src/navigation/history_buttons.dart' show HistoryButtons;
export 'src/navigation/leaving.dart' show Leaving;
export 'src/navigation/navigation.dart' show Navigation;
export 'src/page/page_area.dart' show NoticeLine, PageArea, TitleLine;
export 'src/page/pages.dart' show PageCover, Pages;
export 'src/portal.dart' show Portal, PortalCore;
export 'src/theme/portal_theme.dart' show PortalTheme;
