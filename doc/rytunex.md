# RyTuneX profile audit

Reviewed the installed **1.6.2.0** against [v1.6.2](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Package.appxmanifest).
The [backup](../assets/RyTuneX/RyTuneX_Backup.reg) stores switches under
`HKLM\SOFTWARE\RyTuneX\Optimizations`. The [importer](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Views/SettingsPage.xaml.cs#L387-L442)
merges it and enumerates the resulting key, including any older entries.
Only DWORD 1 triggers the [toggle dispatcher](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizationOptions.cs).
Zero skips a toggle without undoing it. WindowsUpdatesMode uses a separate
string switch. No optimization import CLI was identified in the
[launch code](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/App.xaml.cs#L123) or manifest.

On persistent personal Windows desktops, the hooks select groups from the
[catalog](../home/.chezmoitemplates/windows/registry/rytunex.yaml) using the
backup above. Keep the original UTF-16LE BOM and ASCII export syntax. Only
`"Name"=dword:00000001` in the Optimizations section selects a reviewed group.
For repeated names the last assignment wins. Zero or omission stops management
without restoring previous values. Unknown switches cannot add registry targets.

The current backup selects 58 of 65 mapped groups. Of these, 56 select registry entries (73 user and 84 machine targets) and eight select maintenance actions. Six groups use both hooks.
**Managed** covers the listed operations. **Partial** excludes some
operations from 15 selected handlers. Three mapped switches are off in the backup, four need device consent and six have no mapping.
The 157 registry targets comprise up to 153 value writes, one key creation and three named deletions. Missing values need no action.
An unexpected registry type stops that scope before writes. No keys are deleted.
The separate EnableDynamicContentInWSB policy is independent of RyTuneX.
Either owner of a shared target selects it once, even if both switches are on.
This applies to Drivers and TelemetryServices, ClipboardSync and CloudClipboard,
and NewsAndInterests and QuickAccessHistory.

Preview all three hooks and save previous values before applying. Machine changes
affect all users and can request elevation. SnapAssist disables docking and
flyouts. The hooks never import the backup, run RyTuneX or restart Explorer.
Windows may ignore legacy settings or require a new sign-in. Recheck the
pinned handlers when changing the catalog or backup.

## Device options

The [options file](../home/.chezmoitemplates/windows/registry/device-options.yaml)
requires a YAML boolean `true` in addition to the matching backup switch.
All four default to false. This file affects every machine using this checkout.
Review before enabling. PrintService prevents printing including PDF output,
SensorServices can affect rotation and brightness, and Biometrics can prevent
fingerprint or face sign-in. Verify another sign-in method first. SysMain
also changes three prefetch values. Save those and the biometric policy
separately because service recovery does not cover registry entries.

## Services and scheduled tasks

The [maintenance hook](../home/.chezmoiscripts/windows/maintenance/run_onchange_after_rytunex.ps1.tmpl)
checks ten [services](../home/.chezmoitemplates/windows/services/rytunex.ps1)
and five [tasks](../home/.chezmoitemplates/windows/scheduled-tasks/rytunex.ps1)
by exact name. Missing targets are skipped. Pending changes trigger elevation
and a second preflight. The hook saves the first startup mode and running state
or task enabled flag under `HKLM\SOFTWARE\Chezmoi\RyTuneX\OriginalState`
before applying changes. It stops services without forcing dependent services
to stop and disables tasks without deleting them. This can interrupt fax,
HomeGroup, Insider, error reporting and diagnostic features. The VS collector
only changes startup mode, preserving its live state even during recovery. A failure during execution can leave earlier
changes in place.

From the repository root in elevated PowerShell, preview recovery with
`./scripts/windows/registry/restore-rytunex-maintenance.ps1 -WhatIf`.
Omit `-WhatIf` to restore all available service and task snapshots, including
delayed startup. This does not restore registry policies. Deselect the relevant
switches before recovery to prevent a later hook run from disabling them again.
Snapshots persist after recovery.

## Coverage

The last column summarizes targets and reasons for exclusion. Follow each
handler for the full commands. Deferred entries have no effect through this hook.
The table describes intended operations, not proof of their success on a host.

| Option | Saved | Handler | Decision and principal effects |
| --- | --- | --- | --- |
| AutoComplete | 1 | [DisableAutoComplete](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L374) | Managed (User). Deletes Append Completion and AutoSuggest (REG_SZ) |
| CrashDump | 1 | [EnableCrashDump](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L282) | Managed (Machine). CrashDumpEnabled |
| RemoteAssistance | 1 | [DisableRemoteAssistance](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L287) | Managed (Machine). fAllowToGetHelp |
| WindowShake | 1 | [DisableWindowShake](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L292) | Managed. Explorer\Advanced\DisallowShaking = 1 |
| TaskTimeouts | 0 | [AdjustTaskTimeouts](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L303) | Mapped (User). Skipped. Enabling forces AutoEndTasks and shorter timeouts, risking unsaved work |
| SystemProfile | 0 | [OptimizeSystemProfile](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L340) | Mapped (Machine). Skipped. Multimedia scheduling, network throttling and GPU scheduling |
| SysMain | 1 | [DisableSysMain](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L668) | Opt-in. Stop and disable SysMain and set three prefetch values |
| Drivers | 1 | [ExcludeDrivers](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1503) | Partial (Machine). PreventDeviceMetadataFromNetwork only. Leaves driver search unchanged. The separate machine policy excludes drivers from quality updates |
| ServiceHostSplitting | 0 | [DisableServiceHostSplitting](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L249) | Skipped at import. Would change service hosting across the machine |
| LegacyBootMenu | 1 | [EnableLegacyBootMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L239) | Deferred. Changes BCD boot menu policy |
| Cortana | 1 | [DisableCortana](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L819) | Managed (User + Machine). IsDeviceSearchHistoryEnabled, AllowCortana, DisableWebSearch, ConnectedSearchUseWeb, ConnectedSearchUseWebOverMeteredConnections, HistoryViewEnabled, DeviceHistoryEnabled, AllowSearchToUseLocation, BingSearchEnabled, CortanaConsent, AllowCloudSearch |
| StoreUpdates | 1 | [DisableStoreUpdates](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1070) | Partial (User + Machine). Consumer content and preinstalled apps only. Store updates stay unchanged |
| AutomaticUpdates | 1 | None | No matching toggle. See WindowsUpdatesMode. |
| SmartScreen | 1 | [DisableSmartScreen](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1595) | Deferred. user and machine settings including SaveZoneInformation, ScanWithAntiVirus, ShellSmartScreenLevel |
| AdvertisingID | 1 | [DisableAdvertisingID](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1146) | Managed (User + Machine). Enabled, DisabledByGroupPolicy |
| BluetoothAdvertising | 1 | [DisableBluetoothAdvertising](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1152) | Managed (Machine). AllowAdvertising = 0 |
| NewsAndInterests | 1 | [DisableNewsAndInterests](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1117) | Managed. Feeds\ShellFeedsTaskbarViewMode = 2 |
| TailoredExperiences | 1 | [DisableTailoredExperiences](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1129) | Partial (User). Current SID only. Excludes the default hive |
| SpotlightFeatures | 1 | [DisableSpotlightFeatures](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1122) | Managed (User). RotatingLockScreenOverlayEnabled, RotatingLockScreenEnabled, DisableWindowsSpotlightFeatures |
| CloudOptimizedContent | 1 | [DisableCloudOptimizedContent](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1136) | Managed (Machine). DisableCloudOptimizedContent |
| FeedbackNotifications | 1 | [DisableFeedbackNotifications](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1141) | Managed (Machine). DoNotShowFeedbackNotifications |
| TelemetryServices | 1 | [DisableTelemetryServices](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L455) | Partial (User + Machine). NumberOfSIUFInPeriod, CEIPEnable, AllowExperimentation, PublishUserActivities, AllowTelemetry and PreventDeviceMetadataFromNetwork. Stop and disable DiagTrack and diagnosticshub.standardcollector.service only. Preserve device management, diagnostic hosts, compatibility and MRT |
| EdgeTelemetry | 1 | [DisableEdgeTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1776) | Partial (Machine + User). Reporting, feedback and recommendations. Leaves SmartScreen and PUA protection alone |
| VisualStudioTelemetry | 1 | [DisableVisualStudioTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1856) | Managed (User + Machine). Reporting and feedback. Selects one VSCommon branch by OS bitness. Set ConcurrentDownloads to 2. Disable VSStandardCollectorService150 startup only |
| NvidiaTelemetry | 1 | [DisableNvidiaTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1904) | Managed. Stop and disable NvTelemetryContainer and disable three exact NVIDIA telemetry tasks |
| ChromeTelemetry | 1 | [DisableChromeTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1926) | Partial (Machine). Reporting and feedback. Excludes ChromeCleanupEnabled |
| FirefoxTelemetry | 1 | [DisableFirefoxTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1944) | Managed (Machine). DisableTelemetry and DisableDefaultBrowserAgent policies plus two Firefox Default Browser Agent tasks |
| ActivityFeed | 1 | [DisableActivityFeed](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1216) | Managed (Machine). EnableActivityFeed |
| Cdp | 1 | [DisableCdp](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1221) | Managed (Machine). EnableCdp |
| DiagnosticsToast | 1 | [DisableDiagnosticsToast](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1225) | Partial (User). ShowedToastAtLevel for the current SID only |
| OnlineSpeechPrivacy | 1 | [DisableOnlineSpeechPrivacy](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1231) | Managed (User). HasAccepted |
| Biometrics | 1 | [DisableBiometrics](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1370) | Opt-in. Disable the Biometrics policy |
| HandwritingDataSharing | 1 | [DisableHandwritingDataSharing](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1162) | Managed (Machine). PreventHandwritingDataSharing |
| TextInputDataCollection | 1 | [DisableTextInputDataCollection](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1167) | Managed (Machine). AllowLinguisticDataCollection |
| SafeSearchMode | 1 | [DisableSafeSearchMode](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1177) | Managed (User). SafeSearchMode = 0 disables search filtering |
| ActivityUploads | 1 | [DisableActivityUploads](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1182) | Managed (Machine). UploadUserActivities |
| ClipboardSync | 1 | [DisableClipboardSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1187) | Managed (Machine). AllowCrossDeviceClipboard |
| MessageSync | 1 | [DisableMessageSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1192) | Managed (Machine). AllowMessageSync |
| SettingSync | 1 | [DisableSettingSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1197) | Managed (Machine). DisableCredentialsSettingSync, DisableCredentialsSettingSyncUserOverride, DisableApplicationSettingSync, DisableApplicationSettingSyncUserOverride |
| VoiceActivation | 1 | [DisableVoiceActivation](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1205) | Managed (Machine). LetAppsActivateWithVoice |
| FindMyDevice | 1 | [DisableFindMyDevice](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1210) | Managed (Machine). Set AllowFindMyDevice and LocationSyncEnabled to zero. This disables device finding and location sync |
| SMBv1 | 1 | [DisableSMBAsync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L775) | Managed (Machine). LanmanServer\Parameters\SMB1 = 0 disables SMB1 on the server only. Leaves SMB2 and the client unchanged |
| WindowsDarkMode | 1 | [EnableWindowsDarkMode](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L709) | Partial (User). User theme values only. No Explorer restart |
| HomeGroup | 1 | [DisableHomeGroup](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L636) | Managed (Machine). DisableHomeGroup policy and stop and disable HomeGroupListener and HomeGroupProvider |
| PrintService | 1 | [DisablePrintService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L656) | Opt-in. Stop and disable Spooler |
| ErrorReporting | 1 | [DisableErrorReporting](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L785) | Managed (Machine). Reporting values and stop and disable WerSvc and wercplsupport |
| GameBar | 1 | [DisableGameBar](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1380) | Managed (User + Machine). AppCaptureEnabled, AudioCaptureEnabled, CursorCaptureEnabled, UseNexusForGameBarEnabled, ShowStartupPanel, GameDVR_Enabled, AllowGameDVR |
| MyPeople | 1 | [DisableMyPeople](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1493) | Managed. Explorer\Advanced\People\PeopleBand = 0 |
| SensorServices | 1 | [DisableSensorServices](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1109) | Opt-in. Stop and disable SensrSvc and SensorService |
| WindowsInk | 1 | [DisableWindowsInk](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1527) | Managed (Machine + User). AllowWindowsInkWorkspace, AllowSuggestedAppsInWindowsInkWorkspace, EnableInkingWithTouch |
| FaxService | 1 | [DisableFaxService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1568) | Managed. Stop and disable Fax |
| InsiderService | 1 | [DisableInsiderService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1584) | Managed (Machine). PreviewBuilds policies, HideInsiderPage and stop and disable wisvc |
| CloudClipboard | 1 | [DisableCloudClipboard](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1619) | Managed (Machine + User). Clipboard history and cross-device sync |
| StickyKeys | 1 | [DisableStickyKeys](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1635) | Partial (User). Clear only the shortcut bit (0x04) in existing StickyKeys, ToggleKeys and Keyboard Response Flags. Preserve other accessibility choices |
| EndTask | 1 | [EnableEndTask](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1969) | Managed. Explorer\Advanced\TaskbarDeveloperSettings\TaskbarEndTask = 1 |
| ClassicContextMenu | 1 | [EnableClassicContextMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L734) | Partial (User). Creates the missing InprocServer32 key only. Preserves existing values and subkeys. No Explorer restart |
| RecommendedSectionStartMenu | 1 | [DisableRecommendedSectionStartMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L191) | Partial (Machine). Explorer and PolicyManager Start policies only. No education override |
| TaskbarToLeft | 0 | [AlignTaskbarToLeft](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1683) | Mapped (User). Skipped. TaskbarAl = 0 when selected |
| SnapAssist | 1 | [DisableSnapAssist](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1693) | Managed (User). EnableSnapAssistFlyout, EnableSnapBar, DockMoving |
| Widgets | 1 | [DisableWidgets](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1707) | Managed (User + Machine). TaskbarDa, EnableFeeds, AllowNewsAndInterests |
| Chat | 1 | [DisableChat](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1721) | Managed. Explorer\Advanced\TaskbarMn = 0 |
| Stickers | 1 | [DisableStickers](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1751) | Managed (Machine). Deletes EnableStickers (DWORD) |
| EdgeDiscoverBar | 1 | [DisableEdgeDiscoverBar](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1762) | Managed (Machine + User). HubsSidebarEnabled, HubsSidebarEnabled, WebWidgetAllowed |
| CoPilotAI | 1 | [DisableCoPilotAI](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1808) | Partial (Machine + User). TurnOffWindowsCopilot policies and ShowCopilotButton. Leaves files, services and Explorer alone |
| WindowsRecall | 1 | [DisableWindowsRecall](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L141) | Partial (Machine + User). Snapshot and analysis policies only. No service, task, feature or package changes |
| SpellingAndTypingFeatures | 1 | [DisableSpellingAndTypingFeatures](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1541) | Managed (User). EnableAutocorrection, EnableSpellchecking, InsightsEnabled, EnableDoubleTapSpace, EnablePredictionSpaceInsertion, EnableTextPrediction |
| OptimizeNTFS | 1 | [EnableOptimizeNTFS](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L225) | Deferred. Changes fsutil behavior and NTFS tuning |
| QuickAccessHistory | 1 | [DisableQuickAccessHistory](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1402) | Partial (User + Machine). Explorer, feeds and Meet Now values. Excludes File History. Shares ShellFeedsTaskbarViewMode with NewsAndInterests |
| InputPersonalization | 1 | [DisableInputPersonalization](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1172) | Managed (Machine). AllowInputPersonalization |
| WindowsAI | 1 | [DisableWindowsAI](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L8) | Partial (User + Machine). Gaming Copilot, Notepad, Paint, Edge AI, Windows Intelligence, search highlights, agent connectors, OneDrive people processing and user search suggestions. Leaves capture and sidebar to their own groups. Skips camera, speech, component removal and Explorer restart |
| WindowsUpdatesMode | Disabled | [SetWindowsUpdatesDisabled](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1017) | Skipped. The [independent machine policy](chezmoi.md) pins the installed release and allows quality updates without changing services or tasks |
