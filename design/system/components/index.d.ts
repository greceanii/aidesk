import type * as React from 'react';

/** SF Symbol names the app uses; the prototype draws stand-ins of the same names. */
export type IconName = string;
export type Agent = 'shell' | 'claude' | 'codex';
/** A session's state (phase 04): filled = the agent reported it, ring = the process alone. */
export type SessionState = 'working' | 'waiting' | 'finished' | 'turnFailed' | 'idle' | 'running' | 'launchFailed' | 'ended';
export type FeedbackKind = 'info' | 'warning' | 'error' | 'success';
export type TimelineCategory = 'session' | 'run' | 'input' | 'output' | 'task' | 'agent' | 'attention' | 'history' | 'resume' | 'reattach' | 'note' | 'other';
export type ChangeKind = 'added' | 'modified' | 'deleted' | 'renamed' | 'untracked' | 'conflict' | 'copied' | 'typeChanged';
/** A piece of coloured text: `c` is a syntax kind (`keyword`…), `tN` an ANSI text colour or `bN` an ANSI background. */
export type Segment = string | { t: string; c?: string; b?: boolean; cursor?: boolean; sel?: boolean; style?: React.CSSProperties };

export interface IconProps { name: IconName; size?: number; label?: string; className?: string; style?: React.CSSProperties }
export declare function Icon(props: IconProps): React.ReactElement;

export interface WindowProps { theme?: 'light' | 'dark'; inactive?: boolean; width?: number; height?: number; label?: string; children?: React.ReactNode; style?: React.CSSProperties }
export declare function Window(props: WindowProps): React.ReactElement;

export interface TopBarProps {
  project?: string; folder?: string; branch?: string; environment?: string; missing?: boolean;
  attention?: { kind?: FeedbackKind; text: string }; sidebar?: boolean; split?: boolean; sidePanel?: boolean; fullScreen?: boolean;
}
export declare function TopBar(props: TopBarProps): React.ReactElement;

export interface StatusBarProps { left?: React.ReactNode; dot?: SessionState; state?: React.ReactNode; right?: React.ReactNode }
export declare function StatusBar(props: StatusBarProps): React.ReactElement;

export interface IslandProps { as?: string; label?: string; className?: string; style?: React.CSSProperties; children?: React.ReactNode }
export declare function Island(props: IslandProps): React.ReactElement;

export interface IconButtonProps { icon: IconName; label: string; text?: string; menu?: boolean; on?: boolean; small?: boolean; hover?: boolean; pressed?: boolean; disabled?: boolean; size?: number }
export declare function IconButton(props: IconButtonProps): React.ReactElement;

export interface StatusDotProps { state: SessionState; unread?: boolean }
export declare function StatusDot(props: StatusDotProps): React.ReactElement;

export interface AttentionBadgeProps { count: number; kind?: FeedbackKind }
export declare function AttentionBadge(props: AttentionBadgeProps): React.ReactElement;

export interface ChipProps { kind?: FeedbackKind; children: React.ReactNode }
export declare function Chip(props: ChipProps): React.ReactElement;

export interface BannerAction { label: string; prominent?: boolean; disabled?: boolean }
export interface BannerProps { kind?: FeedbackKind; icon?: IconName; title?: React.ReactNode; actions?: Array<string | BannerAction>; compact?: boolean; link?: string; children?: React.ReactNode; style?: React.CSSProperties }
export declare function Banner(props: BannerProps): React.ReactElement;

export interface TabRowProps { count: number; scrollBack?: boolean; scrollForward?: boolean; children?: React.ReactNode }
export declare function TabRow(props: TabRowProps): React.ReactElement;

export interface TabProps {
  title: string; agent?: Agent; mark?: string; icon?: IconName; state?: SessionState; unread?: boolean;
  selected?: boolean; inactive?: boolean; hover?: boolean; inSecondPane?: boolean;
  /** A file tab: no state dot; true draws the accent dot of unsaved changes. */
  dirty?: boolean;
  /** The close mark: every session tab (phase 11.8, "Close Session (⌘W)") and a file tab. */
  closable?: boolean;
}
export declare function Tab(props: TabProps): React.ReactElement;

export interface PaneHeaderProps {
  title: string; folder?: string; state?: SessionState; stateText?: string; unread?: boolean; process?: string; focused?: boolean;
  /** A History or Resumed chip as data (for x-import), or any nodes as `chips`. */
  chip?: { kind?: FeedbackKind; text: string }; chips?: React.ReactNode;
  /** The second pane's session picker: its label as data, or a node as `picker`. */
  pickerLabel?: string; picker?: React.ReactNode;
}
export declare function PaneHeader(props: PaneHeaderProps): React.ReactElement;

export interface SectionHeaderProps { chevron?: boolean; open?: boolean; count?: number; children: React.ReactNode }
export declare function SectionHeader(props: SectionHeaderProps): React.ReactElement;

export interface ListRowProps {
  title: React.ReactNode; detail?: React.ReactNode; end?: React.ReactNode; icon?: IconName; lead?: React.ReactNode;
  /** A session's state dot as the lead (an attention row); its unread ring is on unless `unread` is false. */
  dot?: SessionState; unread?: boolean; /** After the body, before the badge: a spinner, an eye. */ trail?: React.ReactNode; badge?: { count: number; kind: FeedbackKind }; selected?: boolean; inactive?: boolean; hover?: boolean; style?: React.CSSProperties }
export declare function ListRow(props: ListRowProps): React.ReactElement;

export interface SearchButtonProps { label?: string }
export declare function SearchButton(props: SearchButtonProps): React.ReactElement;

/** A checkout of a project: its main folder or a git worktree of its repository (made in AIDesk or elsewhere). `missing`: its folder is gone. */
export interface WorktreeItem { branch: string; detail?: string; missing?: boolean; /** Hidden from the tree and shown for now: dimmed, with an eye that unhides it (gate 3). */ hidden?: boolean; /** `git worktree remove` under way: dimmed, "removing…", a spinner. */ removing?: boolean; /** An agent is working in one of its sessions: the activity ring after the name. */ working?: boolean; badge?: { count: number; kind: FeedbackKind }; selected?: boolean; inactive?: boolean; hover?: boolean }
/** A project in the projects island. `missing`: its folder is gone.
 *  With `worktrees`, the row folds (`open`, default true) and lists the main folder (`main`, branch "main" by default) and each worktree under it;
 *  `detail` and `badge` are then the project's totals, the badge shown only while folded. */
export interface ProjectItem { name: string; detail?: string; pinned?: boolean; missing?: boolean; /** An agent is working in any of its sessions, worktrees included. */ working?: boolean; badge?: { count: number; kind: FeedbackKind }; selected?: boolean; inactive?: boolean; hover?: boolean;
  main?: Partial<WorktreeItem>; worktrees?: WorktreeItem[]; open?: boolean;
  /** How many worktrees are hidden: an eye with the number after the name; `showHidden` lists them for now (gate 3). */
  hiddenCount?: number; showHidden?: boolean }
export interface ProjectGroup { title: string; open?: boolean; projects: ProjectItem[] }
export interface ProjectsIslandProps { search?: boolean; pinned?: ProjectItem[]; groups?: ProjectGroup[]; projects?: ProjectItem[]; addProject?: boolean; style?: React.CSSProperties }
export declare function ProjectsIsland(props: ProjectsIslandProps): React.ReactElement;

/** A session that needs the user. `reason` replaces the state's words ("needs permission", "needs an answer"). */
export interface AttentionItem { title: string; project?: string; /** The worktree the session runs in: "lumen-shop › fix-cart". */ worktree?: string; state: SessionState; reason?: string; time?: string; unread?: boolean; selected?: boolean; hover?: boolean }
export interface AttentionIslandProps { items?: AttentionItem[]; emptyText?: string; style?: React.CSSProperties }
export declare function AttentionIsland(props: AttentionIslandProps): React.ReactElement;

export interface PopupProps { label?: string; width?: number; style?: React.CSSProperties; children?: React.ReactNode }
export declare function Popup(props: PopupProps): React.ReactElement;

export interface SessionRowProps { title: string; agent: Agent; state: SessionState; unread?: boolean; environment: string; stateText?: string; time: string; note?: string; selected?: boolean }
export declare function SessionRow(props: SessionRowProps): React.ReactElement;

export interface TreeRowProps { name: string; kind: 'folder' | 'file'; depth?: number; open?: boolean; selected?: boolean; dim?: boolean; link?: 'link' | 'back'; note?: string; warning?: string }
export declare function TreeRow(props: TreeRowProps): React.ReactElement;

/** Grouped by directory: leave out `folder` and give the file's `depth` under its folder's `TreeRow`. */
export interface ChangeRowProps { name: string; kind: ChangeKind; folder?: string; oldName?: string; depth?: number; selected?: boolean }
export declare function ChangeRow(props: ChangeRowProps): React.ReactElement;

/** `mode`: `editable` (the default since phase 10: no chip, saved as you type), `read-only` (a limited file), `unsaved` (only with save as you type off), `diff`. */
export interface EditorBarProps { path: string; mode?: 'editable' | 'read-only' | 'unsaved' | 'diff'; actions?: Array<string | BannerAction> }
export declare function EditorBar(props: EditorBarProps): React.ReactElement;

export interface CodeViewProps { lines: Segment[][]; start?: number; caretLine?: number; caret?: boolean; readOnly?: boolean; label?: string; style?: React.CSSProperties }
export declare function CodeView(props: CodeViewProps): React.ReactElement;

export interface DiffLine { kind?: 'ctx' | 'add' | 'del' | 'mod' | 'hunk'; old?: number; new?: number; text?: string; segments?: Segment[] }
export interface DiffViewProps { lines: DiffLine[]; style?: React.CSSProperties }
export declare function DiffView(props: DiffViewProps): React.ReactElement;

/** `state`: "Saving…", "Saved 14:04:05" or "Not saved — <reason>" at the end; `problem` draws it in `text-warning`. */
export interface EditorStatusProps { items: string[]; state?: string; problem?: boolean }
export declare function EditorStatus(props: EditorStatusProps): React.ReactElement;

export type TerminalLine = Segment[] | { segs: Segment[]; bg?: string };
/** `fontSize`: the user's terminal font size in pt (10–20, default 12); the line height follows at × 1.25. */
export interface TerminalProps { lines: TerminalLine[]; fontSize?: number; label?: string; style?: React.CSSProperties }
export declare function Terminal(props: TerminalProps): React.ReactElement;

export interface TimelineRowProps { category: TimelineCategory; title: string; detail?: string; source: string; time: string; warning?: string; selected?: boolean }
export declare function TimelineRow(props: TimelineRowProps): React.ReactElement;

export interface DayHeaderProps { children: React.ReactNode }
export declare function DayHeader(props: DayHeaderProps): React.ReactElement;

export interface FactsProps { items: Array<[string, React.ReactNode]> }
export declare function Facts(props: FactsProps): React.ReactElement;

export interface ButtonProps { prominent?: boolean; small?: boolean; disabled?: boolean; icon?: IconName; style?: React.CSSProperties; children: React.ReactNode }
export declare function Button(props: ButtonProps): React.ReactElement;

export interface SegmentedControlProps { options: string[]; value?: number; label?: string; style?: React.CSSProperties }
export declare function SegmentedControl(props: SegmentedControlProps): React.ReactElement;

export interface FieldProps { label?: string; value?: string; placeholder?: string; hint?: string; error?: string; search?: boolean; shortcut?: string; focused?: boolean; style?: React.CSSProperties }
export declare function Field(props: FieldProps): React.ReactElement;

export interface SwitchProps { on?: boolean; label: string }
export declare function Switch(props: SwitchProps): React.ReactElement;

export interface SettingsRow { label: string; toggle?: boolean; value?: React.ReactNode }
export interface SettingsGroupProps { title?: string; rows: SettingsRow[] }
export declare function SettingsGroup(props: SettingsGroupProps): React.ReactElement;

/** `checked` makes the item a checkbox item: true draws the checkmark, false leaves its column empty. */
export interface MenuItem { label: string; shortcut?: string; disabled?: boolean; hover?: boolean; submenu?: boolean; checked?: boolean }
export interface MenuProps { sections: Array<{ title?: string; items: MenuItem[] }>; style?: React.CSSProperties }
export declare function Menu(props: MenuProps): React.ReactElement;

export interface DialogProps { title: string; message?: string; icon?: IconName; buttons: Array<string | { label: string; prominent?: boolean }> }
export declare function Dialog(props: DialogProps): React.ReactElement;

export interface NotificationProps { title: string; body: string }
export declare function Notification(props: NotificationProps): React.ReactElement;

declare global {
  interface Window {
    AIDesk: {
      Icon: typeof Icon; Window: typeof Window; TopBar: typeof TopBar; StatusBar: typeof StatusBar; Island: typeof Island;
      IconButton: typeof IconButton; StatusDot: typeof StatusDot; AttentionBadge: typeof AttentionBadge; Chip: typeof Chip;
      Banner: typeof Banner; TabRow: typeof TabRow; Tab: typeof Tab; PaneHeader: typeof PaneHeader; SectionHeader: typeof SectionHeader;
      ListRow: typeof ListRow; SearchButton: typeof SearchButton; ProjectsIsland: typeof ProjectsIsland; AttentionIsland: typeof AttentionIsland; Popup: typeof Popup; SessionRow: typeof SessionRow;
      TreeRow: typeof TreeRow; ChangeRow: typeof ChangeRow; EditorBar: typeof EditorBar; CodeView: typeof CodeView;
      DiffView: typeof DiffView; EditorStatus: typeof EditorStatus; Terminal: typeof Terminal; TimelineRow: typeof TimelineRow;
      DayHeader: typeof DayHeader; Facts: typeof Facts; Button: typeof Button; SegmentedControl: typeof SegmentedControl;
      Field: typeof Field; Switch: typeof Switch; SettingsGroup: typeof SettingsGroup; Menu: typeof Menu; Dialog: typeof Dialog;
      Notification: typeof Notification;
    };
  }
}
