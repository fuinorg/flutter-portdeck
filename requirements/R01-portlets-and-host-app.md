# R1 Portlets and the host app

- R1.1 On the desktop, a portlet can be added, updated or removed without building the app, the portal or another portlet again. On a
  phone, portlets come with the app, and a change needs a new build of the app.
- R1.2 A portlet needs neither the portal's inside nor another portlet to be built or to run.
- R1.3 A portlet that does not fit the app is not started, and the person is told why.
- R1.4 A portlet that wants to notify on its own is started with the app, before anybody opened one of its pages. Any other portlet is
  started when it is first needed: for one of its pages, for a menu item that shows its data, for a button, for an event it must not
  miss, or for something another portlet uses from it.
- R1.5 On the desktop, adding, updating or removing a portlet takes effect at the next start of the app, and the person can go back to
  the version before. A running portlet is never unloaded. On a phone, updates come with the app.
- R1.6 The same portlet can also be built into the app, for platforms that do not allow loading it.
- R1.7 On the desktop, two portlets do not have to agree on the versions of the packages they use. Built into one app, they do.
- R1.8 Each portlet has an identifier that no other portlet in the world has, also when different teams build them.

Design: [R01-portlets-and-host-app_design.md](R01-portlets-and-host-app_design.md)
