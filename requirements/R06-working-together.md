# R6 Working together

- R6.1 A choice such as the current project holds for all portlets that care about it.
- R6.2 A portlet can use what another one offers, for example a connection or a sign-in, without knowing it.
- R6.3 A person signs in once for all portlets.
- R6.4 What a portlet uses from another one is there when it asks, also when the other one is not running yet. If nobody offers it, the
  portlet says what is missing.
- R6.5 It can always be seen who relies on whom.
- R6.6 A portlet can tell that something happened, with the data that belong to it, for example "a new machine is available". Every
  portlet that can use it reacts, without either knowing the other.
- R6.7 A portlet gets only the events it asked for.
- R6.8 What a portlet offers or sends has a published description with a version. As long as the main version stays the same, a portlet
  can be exchanged or updated without a change of the others.
- R6.9 If two portlets do not fit together, the person is told so before anything goes wrong.

Design: [R06-working-together_design.md](R06-working-together_design.md)
