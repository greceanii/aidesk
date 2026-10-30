/* @ds-bundle: {"format":4,"namespace":"AIDesk","components":[{"name":"Icon"},{"name":"Window"},{"name":"TopBar"},{"name":"StatusBar"},{"name":"Island"},{"name":"IconButton"},{"name":"StatusDot"},{"name":"AttentionBadge"},{"name":"Chip"},{"name":"Banner"},{"name":"TabRow"},{"name":"Tab"},{"name":"PaneHeader"},{"name":"SectionHeader"},{"name":"ListRow"},{"name":"SearchButton"},{"name":"ProjectsIsland"},{"name":"AttentionIsland"},{"name":"Popup"},{"name":"SessionRow"},{"name":"TreeRow"},{"name":"ChangeRow"},{"name":"EditorBar"},{"name":"CodeView"},{"name":"DiffView"},{"name":"EditorStatus"},{"name":"Terminal"},{"name":"TimelineRow"},{"name":"DayHeader"},{"name":"Facts"},{"name":"Button"},{"name":"SegmentedControl"},{"name":"Field"},{"name":"Switch"},{"name":"SettingsGroup"},{"name":"Menu"},{"name":"Dialog"},{"name":"Notification"}]} */
(function () {
  // React is read at render time, so this file may load before the page's React.
  function h() { return window.React.createElement.apply(window.React, arguments); }
  function cx() { return Array.prototype.filter.call(arguments, Boolean).join(' '); }
  function kids(children) { return children === undefined ? null : children; }

  /* ---------- Icon: stand-ins for the SF Symbols the app uses, by their names ---------- */
  var P = {
    'plus': ['M8 3v10', 'M3 8h10'],
    'xmark': ['M4 4l8 8', 'M12 4l-8 8'],
    'ellipsis': ['M3.5 8h.01', 'M8 8h.01', 'M12.5 8h.01'],
    'chevron.down': ['M4.5 6l3.5 3.5L11.5 6'],
    'chevron.right': ['M6 4.5L9.5 8 6 11.5'],
    'chevron.left': ['M10 4.5L6.5 8l3.5 3.5'],
    'magnifyingglass': ['M7 11.5a4.5 4.5 0 1 0 0-9 4.5 4.5 0 0 0 0 9z', 'M10.3 10.3L13.5 13.5'],
    'list.bullet': ['M6 4.5h7.5', 'M6 8h7.5', 'M6 11.5h7.5', 'M2.8 4.5h.01', 'M2.8 8h.01', 'M2.8 11.5h.01'],
    'sidebar.left': ['M2.5 3.5h11a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1z', 'M6 3.5v9', 'M3 6h1.5', 'M3 8h1.5'],
    'sidebar.right': ['M2.5 3.5h11a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1z', 'M10 3.5v9', 'M11.5 6H13', 'M11.5 8H13'],
    'rectangle.split.2x1': ['M2.5 3.5h11a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1z', 'M8 3.5v9'],
    'rectangle.righthalf.filled': ['M2.5 3.5h11a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1z', 'M8 3.5v9', 'M10 5.5h3', 'M10 8h3', 'M10 10.5h3'],
    'folder': ['M1.8 4.5a1 1 0 0 1 1-1h3.4l1.4 1.5h5.6a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1H2.8a1 1 0 0 1-1-1z'],
    'folder.badge.plus': ['M1.8 4.5a1 1 0 0 1 1-1h3.4l1.4 1.5h5.6a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1H2.8a1 1 0 0 1-1-1z', 'M8 7.5v3.5', 'M6.25 9.25h3.5'],
    'folder.badge.questionmark': ['M1.8 4.5a1 1 0 0 1 1-1h3.4l1.4 1.5h5.6a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1H2.8a1 1 0 0 1-1-1z', 'M6.8 8a1.2 1.2 0 1 1 1.7 1.1c-.4.2-.5.4-.5.8', 'M8 11.3h.01'],
    'doc': ['M4 1.8h5l3 3v9.4H4z', 'M9 1.8v3h3'],
    'doc.text': ['M4 1.8h5l3 3v9.4H4z', 'M9 1.8v3h3', 'M6 8h4', 'M6 10.5h4'],
    'doc.zipper': ['M4 1.8h5l3 3v9.4H4z', 'M9 1.8v3h3', 'M7 4h1', 'M7 6h1', 'M7 8h1'],
    'doc.text.magnifyingglass': ['M4 1.8h5l3 3v9.4H4z', 'M9 1.8v3h3', 'M7.5 10.5a1.6 1.6 0 1 0 0-3.2 1.6 1.6 0 0 0 0 3.2z', 'M8.7 9.7l1.6 1.6'],
    'square.and.pencil': ['M7 3H3.5a1 1 0 0 0-1 1v8.5a1 1 0 0 0 1 1H12a1 1 0 0 0 1-1V9', 'M11.5 2.5l2 2L8 10H6V8z'],
    'arrow.clockwise': ['M12.5 8a4.5 4.5 0 1 1-1.3-3.2', 'M11.5 2.5v2.5H9'],
    'bell': ['M4.5 11V7.5a3.5 3.5 0 0 1 7 0V11l1 1.2h-9z', 'M7 13.8h2'],
    'bell.fill': ['M4.5 11V7.5a3.5 3.5 0 0 1 7 0V11l1 1.2h-9z', 'M7 13.8h2'],
    'exclamationmark.triangle': ['M8 2.5l6 10.5H2z', 'M8 6.5v3', 'M8 11.3h.01'],
    'exclamationmark.triangle.fill': ['M8 2.5l6 10.5H2z', 'M8 6.5v3', 'M8 11.3h.01'],
    'arrow.triangle.branch': ['M5 3.5v9', 'M5 8.5c0-2 6-1.5 6-4.5', 'M11 2.5v1.5'],
    'pin.fill': ['M6 2h4l-.5 4 2 2H4.5l2-2z', 'M8 8v6'],
    'lock': ['M4.5 7h7v6.5h-7z', 'M6 7V5a2 2 0 0 1 4 0v2'],
    'lock.open': ['M4.5 7h7v6.5h-7z', 'M6 7V5a2 2 0 0 1 3.8-.9'],
    'checkmark': ['M3.5 8.5l3 3 6-7'],
    'minus': ['M3 8h10'],
    'eye': ['M1.5 8s2.5-4.5 6.5-4.5S14.5 8 14.5 8 12 12.5 8 12.5 1.5 8 1.5 8z', 'M8 10a2 2 0 1 0 0-4 2 2 0 0 0 0 4z'],
    'eye.slash': ['M1.5 8s2.5-4.5 6.5-4.5S14.5 8 14.5 8 12 12.5 8 12.5 1.5 8 1.5 8z', 'M8 10a2 2 0 1 0 0-4 2 2 0 0 0 0 4z', 'M2.5 13.5l11-11'],
    'checkmark.circle': ['M8 14a6 6 0 1 0 0-12 6 6 0 0 0 0 12z', 'M5.5 8.2l1.7 1.7 3.3-3.6'],
    'xmark.octagon': ['M5.5 2h5L14 5.5v5L10.5 14h-5L2 10.5v-5z', 'M6 6l4 4', 'M10 6l-4 4'],
    'stop.circle': ['M8 14a6 6 0 1 0 0-12 6 6 0 0 0 0 12z', 'M6 6h4v4H6z'],
    'hourglass': ['M4.5 2h7', 'M4.5 14h7', 'M5 2c0 4 6 4 6 6s-6 2-6 6', 'M11 2c0 4-6 4-6 6s6 2 6 6'],
    'arrow.turn.down.right': ['M4 3v5a2 2 0 0 0 2 2h6', 'M10 7.5l2.5 2.5L10 12.5'],
    'arrow.uturn.up': ['M6 13V7a3 3 0 0 1 6 0v6', 'M3.5 9.5L6 7l2.5 2.5'],
    'arrow.right': ['M3 8h10', 'M9.5 4.5L13 8l-3.5 3.5'],
    'plus.square': ['M3 2.5h10a.5.5 0 0 1 .5.5v10a.5.5 0 0 1-.5.5H3a.5.5 0 0 1-.5-.5V3a.5.5 0 0 1 .5-.5z', 'M8 5v6', 'M5 8h6'],
    'play.circle': ['M8 14a6 6 0 1 0 0-12 6 6 0 0 0 0 12z', 'M6.8 5.6l3.6 2.4-3.6 2.4z'],
    'return': ['M12.5 3.5v4a2 2 0 0 1-2 2h-7', 'M6 7l-2.5 2.5L6 12'],
    'text.alignleft': ['M2.5 4h11', 'M2.5 7h7', 'M2.5 10h11', 'M2.5 13h7'],
    'flag': ['M3.5 14V2.5', 'M3.5 3h8l-2 3 2 3h-8'],
    'bubble.left': ['M3 3h10a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1H7l-3 2.5V11H3a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z'],
    'clock.arrow.circlepath': ['M2.5 8a5.5 5.5 0 1 0 1.6-3.9', 'M2.5 2.5v2.5H5', 'M8 5v3l2 1.5'],
    'arrow.uturn.forward.circle': ['M8 14a6 6 0 1 0 0-12 6 6 0 0 0 0 12z', 'M5.5 10V8a2 2 0 0 1 2-2h3', 'M9 4.5L10.5 6 9 7.5'],
    'link': ['M6.5 9.5l3-3', 'M7.5 4.5l1-1a2.5 2.5 0 0 1 3.5 3.5l-1 1', 'M8.5 11.5l-1 1A2.5 2.5 0 0 1 4 9l1-1'],
    'note.text': ['M3 2.5h10v8l-3 3H3z', 'M10 13.5v-3h3', 'M5 5.5h6', 'M5 8h4'],
    'info.circle': ['M8 14a6 6 0 1 0 0-12 6 6 0 0 0 0 12z', 'M8 7.3V11', 'M8 5h.01'],
    'pencil': ['M10.5 3l2.5 2.5L6 12.5H3.5V10z'],
    'terminal': ['M2.5 3h11a1 1 0 0 1 1 1v8a1 1 0 0 1-1 1h-11a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z', 'M4.5 6.5L6.5 8l-2 1.5', 'M8 10h3']
  };
  var FILLED = { 'bell.fill': 1, 'exclamationmark.triangle.fill': 1, 'pin.fill': 1 };
  function Icon(props) {
    var name = props.name, size = props.size || 14, paths = P[name] || P['info.circle'];
    var filled = FILLED[name];
    return h('svg', {
      className: cx('ad-icon', props.className), width: size, height: size, viewBox: '0 0 16 16', fill: 'none',
      stroke: 'currentColor', strokeWidth: 1.3, strokeLinecap: 'round', strokeLinejoin: 'round',
      role: props.label ? 'img' : undefined, 'aria-label': props.label, 'aria-hidden': props.label ? undefined : 'true',
      style: props.style
    }, paths.map(function (d, i) {
      return h('path', { key: i, d: d, fill: filled && i === 0 ? 'currentColor' : 'none' });
    }));
  }
  Icon.names = Object.keys(P);

  /* ---------- Window, top bar, status bar, islands ---------- */
  function Window(props) {
    return h('div', {
      className: cx('ad-root ad-window', props.inactive && 'ad-window-inactive', props.className),
      'data-theme': props.theme, role: 'group', 'aria-label': props.label || 'AIDesk window',
      style: Object.assign({ width: props.width || 1440, height: props.height || 900 }, props.style)
    }, kids(props.children));
  }

  function TopBar(props) {
    var p = props;
    return h('header', { className: 'ad-topbar' },
      p.fullScreen ? null : h('span', { className: 'ad-lights', 'aria-hidden': 'true' }, h('span'), h('span'), h('span')),
      h(IconButton, { icon: 'sidebar.left', label: 'Projects', on: p.sidebar !== false }),
      p.project ? h('div', { className: 'ad-title' },
        h('span', { className: 'ad-title-name' }, p.project),
        p.environment ? h(Chip, { kind: 'info' }, p.environment) : null,
        h('span', { className: 'ad-title-meta ad-trunc' }, p.folder),
        p.branch ? h('span', { className: 'ad-title-meta' }, h(Icon, { name: 'arrow.triangle.branch', size: 12 }), p.branch) : null,
        p.missing ? h('span', { className: 'ad-title-meta ad-title-missing' }, h(Icon, { name: 'exclamationmark.triangle.fill', size: 12 }), 'Folder not found') : null
      ) : null,
      h('span', { className: 'ad-spacer' }),
      p.attention ? h(Banner, { kind: p.attention.kind || 'warning', icon: 'bell.fill', compact: true, link: 'Open' }, p.attention.text) : null,
      p.attention ? h('span', { className: 'ad-spacer' }) : null,
      p.project ? h(IconButton, { icon: 'plus', label: 'New session', text: 'Session', menu: true }) : null,
      p.project ? h(IconButton, { icon: 'rectangle.split.2x1', label: 'Split (⌘D, ⇧⌘D)', on: !!p.split }) : null,
      h(IconButton, { icon: 'sidebar.right', label: 'Side Panel (⌘B)', on: p.sidePanel !== false })
    );
  }

  function StatusBar(props) {
    return h('footer', { className: 'ad-statusbar' },
      props.left ? h('span', { className: 'ad-trunc' }, props.left) : null,
      props.state ? h('span', { style: { display: 'inline-flex', alignItems: 'center', gap: 4 } },
        props.dot ? h(StatusDot, { state: props.dot }) : null, h('span', { className: 'ad-num' }, props.state)) : null,
      h('span', { className: 'ad-statusbar-right' }, props.right));
  }

  function Island(props) {
    var Tag = props.as || 'div';
    return h(Tag, { className: cx('ad-island', props.className), style: props.style, 'aria-label': props.label }, kids(props.children));
  }

  function IconButton(props) {
    return h('button', {
      type: 'button', className: cx('ad-iconbutton', props.on && 'is-on', props.small && 'is-small', props.hover && 'is-hover', props.pressed && 'is-pressed'),
      'aria-label': props.label, title: props.label, disabled: props.disabled, 'aria-pressed': props.on === undefined ? undefined : !!props.on
    }, h(Icon, { name: props.icon, size: props.size || 15 }), props.text ? h('span', null, props.text) : null,
      props.menu ? h(Icon, { name: 'chevron.down', size: 10 }) : null);
  }

  /* ---------- States and feedback ---------- */
  var FILLED_STATES = { working: 1, waiting: 1, finished: 1, turnFailed: 1, idle: 1 };
  var STATE_WORDS = {
    working: 'working', waiting: 'waiting for permission', finished: 'task finished', turnFailed: 'turn failed',
    idle: 'ready', running: 'running', launchFailed: 'could not start', ended: 'exited'
  };
  function StatusDot(props) {
    var s = props.state || 'running';
    return h('span', {
      className: cx('ad-dot', 's-' + s, FILLED_STATES[s] && 'is-filled', props.unread && 'is-unread'), 'aria-hidden': 'true',
      title: STATE_WORDS[s] + (props.unread ? ', needs attention' : '')
    }, h('i'));
  }
  StatusDot.words = STATE_WORDS;

  function AttentionBadge(props) {
    return h('span', { className: cx('ad-badge', 'k-' + (props.kind || 'warning')), 'aria-label': props.count + ' sessions need attention' }, props.count);
  }

  function Chip(props) {
    return h('span', { className: cx('ad-chip', 'k-' + (props.kind || 'info')) }, kids(props.children));
  }

  var KIND_ICONS = { info: 'info.circle', warning: 'exclamationmark.triangle.fill', error: 'xmark.octagon', success: 'checkmark.circle' };
  function Banner(props) {
    var kind = props.kind || 'info';
    if (props.compact) {
      return h('div', { className: cx('ad-banner is-compact', 'k-' + kind), role: 'status' },
        h('span', { className: 'ad-banner-icon' }, h(Icon, { name: props.icon || KIND_ICONS[kind], size: 12 })),
        h('span', { className: 'ad-trunc' }, kids(props.children)),
        props.link ? h('button', { type: 'button', className: 'ad-banner-link' }, props.link) : null);
    }
    return h('div', { className: cx('ad-banner', 'k-' + kind, props.className), role: 'status', style: props.style },
      h('span', { className: 'ad-banner-icon' }, h(Icon, { name: props.icon || KIND_ICONS[kind], size: 14 })),
      h('div', { className: 'ad-banner-body' },
        props.title ? h('div', { className: 'ad-banner-title' }, props.title) : null,
        props.children ? h('div', { className: 'ad-banner-text' }, props.children) : null,
        props.actions && props.actions.length ? h('div', { className: 'ad-banner-actions ad-native' }, props.actions.map(function (a, i) {
          var label = typeof a === 'string' ? a : a.label;
          return h(Button, { key: i, small: true, prominent: a.prominent, disabled: a.disabled }, label);
        })) : null));
  }

  /* ---------- Tabs and pane header ---------- */
  function TabRow(props) {
    return h('div', { className: 'ad-tabrow', role: 'tablist', 'aria-label': 'Sessions' },
      h(IconButton, { icon: 'chevron.left', label: 'Earlier tabs', small: true, disabled: !props.scrollBack }),
      h('div', { className: 'ad-tabs' }, kids(props.children)),
      h(IconButton, { icon: 'plus', label: 'New session (⌘T)' }),
      h('div', { className: 'ad-tabrow-end' },
        h(IconButton, { icon: 'chevron.right', label: 'Later tabs', small: true, disabled: props.scrollForward === false }),
        h(IconButton, { icon: 'list.bullet', label: 'All sessions (⌘E)', text: 'All ' + (props.count || 0) })));
  }

  var MARKS = { shell: '$', claude: '✳', codex: '›' };
  function Tab(props) {
    var mark = props.mark || MARKS[props.agent] || '';
    return h('button', {
      type: 'button', role: 'tab', 'aria-selected': !!props.selected,
      className: cx('ad-tab', props.selected && 'is-selected', props.inactive && 'is-inactive', props.hover && 'is-hover'),
      title: props.title
    },
      props.dirty !== undefined ? null : h(StatusDot, { state: props.state, unread: props.unread }),
      mark ? h('span', { className: 'ad-tab-mark' }, mark) : null,
      props.icon ? h(Icon, { name: props.icon, size: 13, style: { color: 'var(--text-muted)' } }) : null,
      h('span', { className: 'ad-tab-title' }, props.title),
      props.dirty ? h('span', { className: 'ad-tab-dirty', 'aria-label': 'unsaved changes' }) : null,
      props.inSecondPane ? h(Icon, { name: 'rectangle.righthalf.filled', size: 12, style: { color: 'var(--text-muted)' } }) : null,
      props.closable ? h('span', { className: 'ad-tab-close', title: props.dirty === undefined ? 'Close Session (⌘W)' : 'Close' }, h(Icon, { name: 'xmark', size: 10 })) : null);
  }

  function PaneHeader(props) {
    return h('div', { className: cx('ad-paneheader', props.focused && 'is-focused') },
      h('span', { className: 'ad-paneheader-title ad-trunc' }, props.title),
      props.chips ? h('span', { className: 'ad-hrow', style: { gap: 4 } }, props.chips) : null,
      props.chip ? h(Chip, { kind: props.chip.kind || 'info' }, props.chip.text) : null,
      props.folder ? h('span', { className: 'ad-secondary ad-muted ad-trunc' }, props.folder) : null,
      h('span', { className: 'ad-paneheader-state' },
        props.state ? h(StatusDot, { state: props.state, unread: props.unread }) : null,
        h('span', { className: 'ad-num' }, props.stateText || (props.state ? STATE_WORDS[props.state] : '')),
        props.process ? h('span', { className: 'ad-faint' }, props.process) : null),
      props.picker || null,
      props.pickerLabel ? h('span', { className: 'ad-native' }, h(Button, { small: true }, props.pickerLabel, ' ', h(Icon, { name: 'chevron.down', size: 9 }))) : null,
      h(IconButton, { icon: 'ellipsis', label: 'Session actions', small: true }));
  }

  /* ---------- Lists ---------- */
  function SectionHeader(props) {
    return h('div', { className: 'ad-section', role: 'heading', 'aria-level': 3 },
      props.chevron ? h(Icon, { name: props.open === false ? 'chevron.right' : 'chevron.down', size: 10 }) : null,
      kids(props.children),
      props.count !== undefined ? h('span', { className: 'ad-faint', style: { fontWeight: 400 } }, props.count) : null);
  }

  function ListRow(props) {
    var lead = props.lead || (props.dot ? h(StatusDot, { state: props.dot, unread: props.unread !== false }) : null) ||
      (props.icon ? h(Icon, { name: props.icon, size: 14 }) : null);
    return h('button', {
      type: 'button', className: cx('ad-row', props.selected && 'is-selected', props.inactive && 'is-inactive', props.hover && 'is-hover'),
      'aria-current': props.selected ? 'true' : undefined, style: props.style
    },
      lead ? h('span', { className: 'ad-row-lead' }, lead) : null,
      h('span', { className: 'ad-row-body' },
        h('span', { className: 'ad-row-line' }, h('span', { className: 'ad-trunc' }, props.title),
          props.end ? h('span', { className: 'ad-row-end' }, props.end) : null),
        props.detail ? h('span', { className: 'ad-row-detail ad-trunc' }, detailParts(props.detail)) : null),
      props.trail || null,
      props.badge ? h(AttentionBadge, { count: props.badge.count, kind: props.badge.kind }) : null);
  }

  // "N running" in a row's detail stands out in secondary-strong (the second beta day, F16).
  function detailParts(detail) {
    if (typeof detail !== 'string') return detail;
    return detail.split(/(\d+ running)/).map(function (part, i) {
      return /^\d+ running$/.test(part) ? h('span', { key: i, className: 'ad-row-running' }, part) : part;
    });
  }

  function SearchButton(props) {
    return h('button', { type: 'button', className: 'ad-searchbutton', 'aria-label': 'Search projects and sessions (⌘K)' },
      h(Icon, { name: 'magnifyingglass', size: 13 }), h('span', null, props.label || 'Search'), h('kbd', null, '⌘K'));
  }

  /* ---------- The left column: the projects island and the Attention island ---------- */
  function disclosure(has, open) {
    return h('span', { className: 'ad-disclosure' }, has ? h(Icon, { name: open ? 'chevron.down' : 'chevron.right', size: 10 }) : null);
  }
  /* Work under way in a project or worktree: a turning ring in status-brand; with Reduce Motion, the still working dot. */
  function Activity() {
    return h('span', { className: 'ad-activity', role: 'img', 'aria-label': 'Agents working', title: 'Agents working' });
  }
  function named(name, working) {
    return working ? h('span', { className: 'ad-named' }, h('span', { className: 'ad-trunc' }, name), h(Activity)) : name;
  }
  function worktreeRow(w, key) {
    var icon = w.missing ? 'folder.badge.questionmark' : (w.main ? 'folder' : (w.hidden ? 'eye.slash' : 'arrow.triangle.branch'));
    /* Removing (gate 3): dimmed, "removing…" and a spinner until Git is done. A hidden worktree shown for now: an eye that unhides it. */
    var trail = w.removing ? h('span', { className: 'ad-spinner', role: 'img', 'aria-label': 'Removing' })
      : (w.hidden ? h('span', { className: 'ad-unhide', title: 'Unhide' }, h(Icon, { name: 'eye', size: 12 })) : null);
    return h(ListRow, {
      key: key, lead: h('span', { className: 'ad-row-tree is-child' }, h(Icon, { name: icon, size: 14 })),
      title: named(w.branch, w.working), detail: w.removing ? 'removing…' : (w.missing ? 'folder not found' : w.detail),
      badge: w.removing || w.hidden ? null : w.badge, trail: trail,
      selected: w.selected, inactive: w.inactive, hover: w.hover,
      style: w.removing ? { opacity: 0.5 } : (w.hidden ? { color: 'var(--text-secondary)' } : undefined)
    });
  }
  /* The project row's sign of hidden worktrees (gate 3): an eye with their number; on, they are shown. */
  function hiddenToggle(count, shown) {
    return h('span', { className: cx('ad-hidden-toggle', shown && 'is-on'), title: shown ? 'Leave out the hidden worktrees' : count + ' hidden — show them' },
      h(Icon, { name: shown ? 'eye' : 'eye.slash', size: 12 }), h('span', { className: 'ad-num' }, count));
  }
  /* A project's row; with worktrees, its main folder and each worktree follow it as a tree. */
  function projectRow(p, key) {
    var wts = p.worktrees || [], has = wts.length > 0, open = has && p.open !== false;
    var icon = p.missing ? 'folder.badge.questionmark' : (p.pinned ? 'pin.fill' : 'folder');
    var rows = [h(ListRow, {
      key: key, lead: h('span', { className: 'ad-row-tree' }, disclosure(has, open), h(Icon, { name: icon, size: 14 })),
      title: named(p.name, p.working), detail: p.missing ? 'folder not found' : p.detail, badge: open ? null : p.badge,
      trail: p.hiddenCount ? hiddenToggle(p.hiddenCount, p.showHidden) : null,
      selected: p.selected, inactive: p.inactive, hover: p.hover
    })];
    if (open) {
      rows.push(worktreeRow(Object.assign({ branch: 'main' }, p.main, { main: true }), key + '-main'));
      wts.forEach(function (w, i) { rows.push(worktreeRow(w, key + '-w' + i)); });
    }
    return rows;
  }
  function ProjectsIsland(props) {
    var pinned = props.pinned || [], groups = props.groups || [], projects = props.projects || [];
    return h(Island, { className: 'ad-projects', label: 'Projects', style: props.style },
      props.search === false ? null : h(SearchButton, null),
      h('div', { className: 'ad-island-scroll' },
        pinned.length ? [h(SectionHeader, { key: 'pinned' }, 'Pinned')].concat(pinned.map(function (p, i) {
          return projectRow(Object.assign({ pinned: true }, p), 'p' + i);
        })) : null,
        groups.map(function (g, gi) {
          var open = g.open !== false;
          return h('div', { key: 'g' + gi, role: 'group', 'aria-label': g.title },
            h(SectionHeader, { chevron: true, open: open, count: (g.projects || []).length }, g.title),
            open ? (g.projects || []).map(function (p, i) { return projectRow(p, i); }) : null);
        }),
        projects.length ? [h(SectionHeader, { key: 'projects' }, 'Projects')].concat(projects.map(function (p, i) {
          return projectRow(p, 'r' + i);
        })) : null),
      props.addProject === false ? null : h('div', { className: 'ad-island-footer' },
        h(ListRow, { icon: 'folder.badge.plus', title: 'Add Project…' })));
  }
  function AttentionIsland(props) {
    var items = props.items || [];
    return h(Island, { className: 'ad-attention', label: 'Attention', style: props.style },
      h(SectionHeader, { count: items.length || undefined }, 'Attention'),
      items.length ? h('div', { className: 'ad-island-scroll' }, items.map(function (s, i) {
        return h(ListRow, {
          key: i, dot: s.state, unread: s.unread, title: s.title, end: s.time, selected: s.selected, hover: s.hover,
          detail: [s.project ? s.project + (s.worktree ? ' › ' + s.worktree : '') : null, s.reason || STATE_WORDS[s.state]].filter(Boolean).join(' · ')
        });
      })) : h('div', { className: 'ad-attention-empty' }, props.emptyText || 'No session needs you'));
  }

  function Popup(props) {
    return h('div', { className: 'ad-popup', role: 'dialog', 'aria-label': props.label, style: Object.assign({ width: props.width || 640 }, props.style) },
      kids(props.children));
  }

  function SessionRow(props) {
    return h('button', { type: 'button', className: cx('ad-row ad-popup-row', props.selected && 'is-selected'), style: { margin: '0 4px', display: 'grid' } },
      h('span', { className: 'ad-row-line' }, h(StatusDot, { state: props.state, unread: props.unread }),
        h('span', { className: 'ad-tab-mark' }, MARKS[props.agent] || ''),
        h('span', { className: 'ad-trunc' }, props.title),
        props.note ? h('span', { className: 'ad-row-detail ad-trunc' }, props.note) : null),
      h('span', { className: 'ad-row-detail ad-trunc' }, props.environment),
      h('span', { className: 'ad-row-detail ad-trunc' }, props.stateText || STATE_WORDS[props.state]),
      h('span', { className: 'ad-row-detail ad-num ad-trunc' }, props.time));
  }

  function TreeRow(props) {
    var folder = props.kind === 'folder';
    return h('button', {
      type: 'button', className: cx('ad-tree', props.selected && 'is-selected', props.dim && 'is-dim'),
      style: { paddingLeft: 8 + (props.depth || 0) * 14 }, 'aria-expanded': folder ? !!props.open : undefined
    },
      h('span', { className: 'ad-tree-chevron' }, folder ? h(Icon, { name: props.open ? 'chevron.down' : 'chevron.right', size: 10 }) : null),
      h(Icon, { name: folder ? 'folder' : 'doc', size: 14, className: folder ? 'ad-tree-folder' : 'ad-tree-file' }),
      h('span', { className: 'ad-trunc' }, props.name),
      props.link ? h(Icon, { name: props.link === 'back' ? 'arrow.uturn.up' : 'arrow.turn.down.right', size: 11, style: { color: 'var(--text-muted)' } }) : null,
      props.note ? h('span', { className: 'ad-tree-note' }, props.note) : null,
      props.warning ? h('span', { className: 'ad-tree-warning' }, props.warning) : null);
  }

  var LETTERS = { added: 'A', modified: 'M', deleted: 'D', renamed: 'R', untracked: '?', conflict: 'U', copied: 'C', typeChanged: 'T' };
  var FS = { copied: 'added', typeChanged: 'modified' };
  function ChangeRow(props) {
    var kind = props.kind || 'modified', tone = 'fs-' + (FS[kind] || kind);
    // Grouped by directory, a file sits under its folder's TreeRow: `depth` indents it and the folder is left out.
    return h('button', { type: 'button', className: cx('ad-row', props.selected && 'is-selected'), style: { alignItems: 'center', paddingTop: 2, paddingBottom: 2, paddingLeft: 8 + (props.depth || 0) * 14 } },
      h('span', { className: cx('ad-change-letter', tone), 'aria-label': kind }, LETTERS[kind]),
      h('span', { className: cx('ad-trunc', tone) }, props.name),
      props.oldName ? h('span', { className: 'ad-row-detail ad-trunc' }, '← ' + props.oldName) : null,
      props.folder ? h('span', { className: 'ad-row-detail ad-trunc' }, props.folder) : null);
  }

  /* ---------- Editor, diff, terminal ---------- */
  // Phase 10: a text file is editable and saved as you type, so it has no chip; `read-only` is for the
  // limited files, `unsaved` only while save as you type is off.
  var MODES = { 'editable': null, 'editing': null, 'read-only': ['info', 'Read-only'], 'unsaved': ['warning', 'Unsaved'], 'diff': ['info', 'Changes · read-only'] };
  function EditorBar(props) {
    var mode = MODES[props.mode || 'editable'];
    return h('div', { className: 'ad-editorbar' },
      h('span', { className: 'ad-secondary ad-muted ad-trunc' }, props.path),
      mode ? h(Chip, { kind: mode[0] }, mode[1]) : null,
      h('span', { className: 'ad-spacer' }),
      h('span', { className: 'ad-hrow ad-native', style: { gap: 6 } }, (props.actions || []).map(function (a, i) {
        var label = typeof a === 'string' ? a : a.label;
        return h(Button, { key: i, small: true, prominent: a.prominent, disabled: a.disabled }, label);
      })),
      h(IconButton, { icon: 'ellipsis', label: 'File actions', small: true }));
  }

  function segs(list) {
    return (list || []).map(function (s, i) {
      if (typeof s === 'string') return s;
      return h('span', { key: i, className: s.c ? (s.c.charAt(0) === 't' || s.c.charAt(0) === 'b' ? s.c : 'sx-' + s.c) : undefined, style: s.style }, s.t);
    });
  }

  function CodeView(props) {
    return h('div', { className: 'ad-code', style: props.style, role: 'textbox', 'aria-readonly': props.readOnly !== false, 'aria-label': props.label || 'File text' },
      (props.lines || []).map(function (line, i) {
        var n = (props.start || 1) + i;
        return h('div', { key: i, className: cx('ad-code-line', n === props.caretLine && 'is-caret') },
          h('span', { className: 'ad-code-num' }, n),
          h('span', null, segs(line), n === props.caretLine && props.caret !== false ? h('span', { className: 'ad-caret' }) : null));
      }));
  }

  function DiffView(props) {
    return h('div', { className: 'ad-code', style: props.style, role: 'textbox', 'aria-readonly': true, 'aria-label': 'Diff' },
      (props.lines || []).map(function (l, i) {
        return h('div', { key: i, className: cx('ad-diff-line', 'd-' + (l.kind || 'ctx')) },
          h('span', { className: 'ad-diff-num' }, l.kind === 'hunk' ? '' : l.old || ''),
          h('span', { className: 'ad-diff-num' }, l.kind === 'hunk' ? '' : l.new || ''),
          h('span', { style: { paddingLeft: 8 } }, l.kind === 'hunk' ? l.text : segs(l.segments || [l.text])));
      }));
  }

  function EditorStatus(props) {
    // `state`: "Saving…", "Saved 14:04:05" or "Not saved — <reason>" (phase 10), at the end; `problem` colours it.
    return h('div', { className: 'ad-editorstatus' },
      (props.items || []).map(function (t, i) { return h('span', { key: i, className: 'ad-num' }, t); }),
      props.state ? h('span', { className: cx('ad-num', 'ad-editorstatus-state', props.problem && 'is-problem') }, props.state) : null);
  }

  function Terminal(props) {
    // The font size is the user's setting (terminal-font-size-min … -max, default the `terminal` style); the line height follows at × 1.25.
    var size = props.fontSize ? { fontSize: props.fontSize, lineHeight: Math.round(props.fontSize * 1.25) + 'px' } : null;
    return h('div', { className: 'ad-terminal', role: 'img', 'aria-label': props.label || 'Terminal output', style: Object.assign({}, size, props.style) },
      (props.lines || []).map(function (line, i) {
        var bg = line && line.bg;
        var parts = Array.isArray(line) ? line : (line && line.segs) || [];
        return h('div', { key: i, className: 'ad-terminal-line', style: bg ? { background: 'var(--' + bg + ')' } : undefined },
          parts.map(function (s, j) {
            if (typeof s === 'string') return s;
            return h('span', { key: j, className: cx(s.c, s.b && 't-bold', s.cursor && 't-cursor', s.sel && 't-selection'), style: s.style }, s.t);
          }));
      }));
  }

  /* ---------- Timeline ---------- */
  var TL_SYMBOLS = {
    session: 'plus.square', run: 'play.circle', input: 'return', output: 'text.alignleft', task: 'flag', agent: 'bubble.left',
    attention: 'bell', history: 'clock.arrow.circlepath', resume: 'arrow.uturn.forward.circle', reattach: 'link', note: 'note.text', other: 'info.circle'
  };
  function TimelineRow(props) {
    var cat = props.category || 'other';
    return h('div', { className: cx('ad-tl', props.selected && 'is-selected'), role: 'row', 'aria-selected': !!props.selected },
      h(Icon, { name: TL_SYMBOLS[cat], size: 14, className: 'tl-' + cat, style: { marginTop: 1 } }),
      h('div', { className: 'ad-tl-body' },
        h('span', { style: { color: 'var(--text-primary)' } }, props.title),
        props.detail ? h('span', { className: 'ad-muted' }, props.detail) : null,
        props.warning ? h('span', { className: 'ad-tl-warning' }, h(Icon, { name: 'exclamationmark.triangle', size: 11 }), props.warning) : null,
        h('span', { className: 'ad-tl-source' }, props.source)),
      h('span', { className: 'ad-muted ad-num', style: { whiteSpace: 'nowrap' } }, props.time));
  }
  TimelineRow.symbols = TL_SYMBOLS;

  function DayHeader(props) {
    return h('div', { className: 'ad-day', role: 'heading', 'aria-level': 4 }, kids(props.children));
  }

  function Facts(props) {
    return h('dl', { className: 'ad-facts' }, (props.items || []).map(function (f, i) {
      return [h('dt', { key: 't' + i }, f[0]), h('dd', { key: 'd' + i }, f[1])];
    }));
  }

  /* ---------- Native control stand-ins ---------- */
  function Button(props) {
    return h('button', {
      type: 'button', className: cx('ad-button', props.small && 'is-small', props.prominent && 'is-prominent'), disabled: props.disabled, style: props.style
    }, props.icon ? h(Icon, { name: props.icon, size: 12 }) : null, kids(props.children));
  }

  function SegmentedControl(props) {
    return h('div', { className: 'ad-segmented ad-native', role: 'tablist', 'aria-label': props.label, style: props.style },
      (props.options || []).map(function (o, i) {
        return h('button', { key: i, type: 'button', role: 'tab', 'aria-selected': i === (props.value || 0), className: i === (props.value || 0) ? 'is-on' : undefined }, o);
      }));
  }

  function Field(props) {
    var search = props.search;
    var field = h('div', { className: cx('ad-field ad-native', search && 'is-search', props.focused && 'is-focused'), style: props.style },
      search ? h(Icon, { name: 'magnifyingglass', size: 12, style: { color: 'var(--n-place)' } }) : null,
      props.value ? h('span', { className: 'ad-trunc' }, props.value) : h('span', { className: 'ad-field-placeholder ad-trunc' }, props.placeholder),
      props.shortcut ? h('kbd', null, props.shortcut) : null);
    if (!props.label) return field;
    return h('label', { className: 'ad-stack', style: { gap: 4 } }, h('span', { className: 'ad-label' }, props.label), field,
      props.error ? h('span', { className: 'ad-error' }, props.error) : props.hint ? h('span', { className: 'ad-label' }, props.hint) : null);
  }

  function Switch(props) {
    return h('span', { className: cx('ad-switch', props.on && 'is-on'), role: 'switch', 'aria-checked': !!props.on, 'aria-label': props.label });
  }

  function SettingsGroup(props) {
    return h('section', { className: 'ad-native' },
      props.title ? h('div', { className: 'ad-form-title' }, props.title) : null,
      h('div', { className: 'ad-form-group' }, (props.rows || []).map(function (r, i) {
        return h('div', { key: i, className: 'ad-form-row' }, h('span', null, r.label),
          r.toggle !== undefined ? h(Switch, { on: r.toggle, label: r.label }) : h('span', { className: 'ad-muted' }, r.value));
      })));
  }

  function Menu(props) {
    var checks = (props.sections || []).some(function (s) { return s.items.some(function (it) { return it.checked !== undefined; }); });
    return h('div', { className: 'ad-menu ad-native', role: 'menu', style: props.style }, (props.sections || []).map(function (s, i) {
      return h('div', { key: i },
        i ? h('div', { className: 'ad-menu-sep' }) : null,
        s.title ? h('div', { className: 'ad-menu-title' }, s.title) : null,
        s.items.map(function (it, j) {
          var checkable = it.checked !== undefined;
          return h('div', {
            key: j, role: checkable ? 'menuitemcheckbox' : 'menuitem', 'aria-checked': checkable ? !!it.checked : undefined,
            'aria-disabled': it.disabled || undefined, className: cx('ad-menu-item', it.hover && 'is-hover', it.disabled && 'is-disabled')
          },
            checks ? h('span', { className: 'ad-menu-check' }, it.checked ? h(Icon, { name: 'checkmark', size: 11 }) : null) : null,
            h('span', { className: 'ad-trunc' }, it.label), it.shortcut ? h('kbd', null, it.shortcut) : null,
            it.submenu ? h(Icon, { name: 'chevron.right', size: 10, style: { marginLeft: 'auto' } }) : null);
        }));
    }));
  }

  function Dialog(props) {
    return h('div', { className: 'ad-dialog ad-native', role: 'alertdialog', 'aria-label': props.title },
      h('span', { className: 'ad-notification-app', style: { width: 48, height: 48, borderRadius: 12 } }, h(Icon, { name: props.icon || 'terminal', size: 26 })),
      h('h3', null, props.title), props.message ? h('p', null, props.message) : null,
      h('div', { className: 'ad-dialog-buttons' }, (props.buttons || []).map(function (b, i) {
        var label = typeof b === 'string' ? b : b.label;
        return h(Button, { key: i, prominent: b.prominent }, label);
      })));
  }

  function Notification(props) {
    return h('div', { className: 'ad-notification ad-native', role: 'status' },
      h('span', { className: 'ad-notification-app' }, h(Icon, { name: 'terminal', size: 18 })),
      h('div', null, h('strong', null, props.title), h('span', null, props.body)));
  }

  window.AIDesk = Object.assign(window.AIDesk || {}, {
    Icon: Icon, Window: Window, TopBar: TopBar, StatusBar: StatusBar, Island: Island, IconButton: IconButton, StatusDot: StatusDot,
    AttentionBadge: AttentionBadge, Chip: Chip, Banner: Banner, TabRow: TabRow, Tab: Tab, PaneHeader: PaneHeader,
    SectionHeader: SectionHeader, ListRow: ListRow, SearchButton: SearchButton, ProjectsIsland: ProjectsIsland, AttentionIsland: AttentionIsland, Popup: Popup, SessionRow: SessionRow,
    TreeRow: TreeRow, ChangeRow: ChangeRow, EditorBar: EditorBar, CodeView: CodeView, DiffView: DiffView,
    EditorStatus: EditorStatus, Terminal: Terminal, TimelineRow: TimelineRow, DayHeader: DayHeader, Facts: Facts,
    Button: Button, SegmentedControl: SegmentedControl, Field: Field, Switch: Switch, SettingsGroup: SettingsGroup,
    Menu: Menu, Dialog: Dialog, Notification: Notification
  });
})();
