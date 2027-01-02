# RyTuneX profile audit

Reviewed the installed **1.6.2.0** against [v1.6.2](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Package.appxmanifest).
The [backup](../assets/RyTuneX/RyTuneX_Backup.reg) stores switches under
`HKLM\SOFTWARE\RyTuneX\Optimizations`. The [importer](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Views/SettingsPage.xaml.cs#L387-L442)
merges it and enumerates the resulting key, including any older entries.
Only DWORD 1 triggers the [toggle dispatcher](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizationOptions.cs).
Zero skips a toggle without undoing it. WindowsUpdatesMode uses a separate
string switch. No optimization import CLI was identified in the
[launch code](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/App.xaml.cs#L123) or manifest.

On personal Windows desktops that are neither ephemeral nor headless, the
user hook applies the five **Managed** rows to the current SID. The existing
machine-wide Windows Search setting is independent of RyTuneX.

The [catalog](../home/.chezmoitemplates/windows/registry/rytunex.yaml)
offers 40 additional groups (55 user values and 63 machine values). All are
off by default. Set `enabled: true` under an individual name, such as
`SnapAssist`, then preview the rendered registry hooks before applying.
SnapAssist disables docking as well as the flyouts. **Machine** changes
affect all users and can request elevation. **Optional** covers the listed
registry commands. **Partial** deliberately omits some handler operations.
Turning a group off stops managing its values and leaves existing data in place.
Record previous values before opting in if you need to restore them.

The hooks never import the backup, run RyTuneX or force an Explorer restart.
Windows may ignore legacy settings or require a new sign-in. Recheck the
pinned handlers when changing the catalog or backup.

The last column summarizes targets and reasons for exclusion. Follow each
handler for the full commands. Deferred entries have no effect through this hook.
The table describes intended operations, not proof of their success on a host.

| Option | Saved | Handler | Decision and principal effects |
| --- | --- | --- | --- |
| AutoComplete | 1 | [DisableAutoComplete](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L374) | Deferred. Deletes Append Completion and AutoSuggest |
| CrashDump | 1 | [EnableCrashDump](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L282) | Optional (Machine). CrashDumpEnabled |
| RemoteAssistance | 1 | [DisableRemoteAssistance](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L287) | Optional (Machine). fAllowToGetHelp |
| WindowShake | 1 | [DisableWindowShake](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L292) | Managed. Explorer\Advanced\DisallowShaking = 1 |
| TaskTimeouts | 0 | [AdjustTaskTimeouts](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L303) | Skipped at import |
| SystemProfile | 0 | [OptimizeSystemProfile](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L340) | Skipped at import |
| SysMain | 1 | [DisableSysMain](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L668) | Deferred. Stops SysMain and changes prefetch settings |
| Drivers | 1 | [ExcludeDrivers](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1503) | Deferred. machine settings including ExcludeWUDriversInQualityUpdate, value |
| ServiceHostSplitting | 0 | [DisableServiceHostSplitting](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L249) | Skipped at import |
| LegacyBootMenu | 1 | [EnableLegacyBootMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L239) | Deferred. Changes BCD boot menu policy |
| Cortana | 1 | [DisableCortana](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L819) | Optional (User + Machine). IsDeviceSearchHistoryEnabled, AllowCortana, DisableWebSearch, ConnectedSearchUseWeb, ConnectedSearchUseWebOverMeteredConnections, HistoryViewEnabled, DeviceHistoryEnabled, AllowSearchToUseLocation, BingSearchEnabled, CortanaConsent, AllowCloudSearch |
| StoreUpdates | 1 | [DisableStoreUpdates](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1070) | Partial (User + Machine). Consumer content and preinstalled apps only. Store updates stay unchanged |
| AutomaticUpdates | 1 | None | No matching toggle. See WindowsUpdatesMode. |
| SmartScreen | 1 | [DisableSmartScreen](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1595) | Deferred. user and machine settings including SaveZoneInformation, ScanWithAntiVirus, ShellSmartScreenLevel |
| AdvertisingID | 1 | [DisableAdvertisingID](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1146) | Optional (User + Machine). Enabled, DisabledByGroupPolicy |
| BluetoothAdvertising | 1 | [DisableBluetoothAdvertising](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1152) | Deferred. machine settings including AllowAdvertising |
| NewsAndInterests | 1 | [DisableNewsAndInterests](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1117) | Managed. Feeds\ShellFeedsTaskbarViewMode = 2 |
| TailoredExperiences | 1 | [DisableTailoredExperiences](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1129) | Partial (User). Current SID only. Excludes the default hive |
| SpotlightFeatures | 1 | [DisableSpotlightFeatures](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1122) | Optional (User). RotatingLockScreenOverlayEnabled, RotatingLockScreenEnabled, DisableWindowsSpotlightFeatures |
| CloudOptimizedContent | 1 | [DisableCloudOptimizedContent](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1136) | Optional (Machine). DisableCloudOptimizedContent |
| FeedbackNotifications | 1 | [DisableFeedbackNotifications](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1141) | Optional (Machine). DoNotShowFeedbackNotifications |
| TelemetryServices | 1 | [DisableTelemetryServices](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L455) | Partial (User). Only NumberOfSIUFInPeriod. Leaves services, tasks and other policies alone |
| EdgeTelemetry | 1 | [DisableEdgeTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1776) | Partial (Machine + User). Reporting, feedback and recommendations. Leaves SmartScreen and PUA protection alone |
| VisualStudioTelemetry | 1 | [DisableVisualStudioTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1856) | Partial (User + Machine). Reporting and feedback. Excludes ConcurrentDownloads |
| NvidiaTelemetry | 1 | [DisableNvidiaTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1904) | Deferred. Disables driver telemetry services or tasks |
| ChromeTelemetry | 1 | [DisableChromeTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1926) | Partial (Machine). Reporting and feedback. Excludes ChromeCleanupEnabled |
| FirefoxTelemetry | 1 | [DisableFirefoxTelemetry](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1944) | Partial (Machine). DisableTelemetry alone. Excludes the default browser agent and tasks |
| ActivityFeed | 1 | [DisableActivityFeed](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1216) | Optional (Machine). EnableActivityFeed |
| Cdp | 1 | [DisableCdp](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1221) | Optional (Machine). EnableCdp |
| DiagnosticsToast | 1 | [DisableDiagnosticsToast](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1225) | Partial (User). ShowedToastAtLevel for the current SID only |
| OnlineSpeechPrivacy | 1 | [DisableOnlineSpeechPrivacy](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1231) | Optional (User). HasAccepted |
| Biometrics | 1 | [DisableBiometrics](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1370) | Deferred. machine settings including Enabled |
| HandwritingDataSharing | 1 | [DisableHandwritingDataSharing](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1162) | Optional (Machine). PreventHandwritingDataSharing |
| TextInputDataCollection | 1 | [DisableTextInputDataCollection](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1167) | Optional (Machine). AllowLinguisticDataCollection |
| SafeSearchMode | 1 | [DisableSafeSearchMode](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1177) | Deferred. user settings including SafeSearchMode |
| ActivityUploads | 1 | [DisableActivityUploads](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1182) | Optional (Machine). UploadUserActivities |
| ClipboardSync | 1 | [DisableClipboardSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1187) | Optional (Machine). AllowCrossDeviceClipboard |
| MessageSync | 1 | [DisableMessageSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1192) | Optional (Machine). AllowMessageSync |
| SettingSync | 1 | [DisableSettingSync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1197) | Optional (Machine). DisableCredentialsSettingSync, DisableCredentialsSettingSyncUserOverride, DisableApplicationSettingSync, DisableApplicationSettingSyncUserOverride |
| VoiceActivation | 1 | [DisableVoiceActivation](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1205) | Optional (Machine). LetAppsActivateWithVoice |
| FindMyDevice | 1 | [DisableFindMyDevice](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1210) | Deferred. machine settings including AllowFindMyDevice, LocationSyncEnabled |
| SMBv1 | 1 | [DisableSMBAsync](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L775) | Deferred. LanmanServer\Parameters\SMB1 = 0. Does not select SMBv2 |
| WindowsDarkMode | 1 | [EnableWindowsDarkMode](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L709) | Partial (User). User theme values only. No Explorer restart |
| HomeGroup | 1 | [DisableHomeGroup](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L636) | Partial (Machine). DisableHomeGroup policy alone. No service changes |
| PrintService | 1 | [DisablePrintService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L656) | Deferred. Stops and disables Spooler |
| ErrorReporting | 1 | [DisableErrorReporting](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L785) | Partial (Machine). Reporting values only. No service changes |
| GameBar | 1 | [DisableGameBar](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1380) | Optional (User + Machine). AppCaptureEnabled, AudioCaptureEnabled, CursorCaptureEnabled, UseNexusForGameBarEnabled, ShowStartupPanel, GameDVR_Enabled, AllowGameDVR |
| MyPeople | 1 | [DisableMyPeople](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1493) | Managed. Explorer\Advanced\People\PeopleBand = 0 |
| SensorServices | 1 | [DisableSensorServices](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1109) | Deferred. Stops and disables sensor services |
| WindowsInk | 1 | [DisableWindowsInk](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1527) | Optional (Machine + User). AllowWindowsInkWorkspace, AllowSuggestedAppsInWindowsInkWorkspace, EnableInkingWithTouch |
| FaxService | 1 | [DisableFaxService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1568) | Deferred. Stops and disables Fax |
| InsiderService | 1 | [DisableInsiderService](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1584) | Deferred. Stops wisvc and changes preview policies |
| CloudClipboard | 1 | [DisableCloudClipboard](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1619) | Partial (Machine + User). History only. Select ClipboardSync separately for cross-device behavior |
| StickyKeys | 1 | [DisableStickyKeys](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1635) | Deferred. Replaces accessibility flags for StickyKeys, ToggleKeys and FilterKeys |
| EndTask | 1 | [EnableEndTask](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1969) | Managed. Explorer\Advanced\TaskbarDeveloperSettings\TaskbarEndTask = 1 |
| ClassicContextMenu | 1 | [EnableClassicContextMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L734) | Deferred. Creates CLSID override and restarts Explorer |
| RecommendedSectionStartMenu | 1 | [DisableRecommendedSectionStartMenu](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L191) | Partial (Machine). Explorer policy alone. No PolicyManager or education overrides |
| TaskbarToLeft | 0 | [AlignTaskbarToLeft](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1683) | Skipped at import |
| SnapAssist | 1 | [DisableSnapAssist](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1693) | Optional (User). EnableSnapAssistFlyout, EnableSnapBar, DockMoving |
| Widgets | 1 | [DisableWidgets](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1707) | Optional (User + Machine). TaskbarDa, EnableFeeds, AllowNewsAndInterests |
| Chat | 1 | [DisableChat](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1721) | Managed. Explorer\Advanced\TaskbarMn = 0 |
| Stickers | 1 | [DisableStickers](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1751) | Deferred. Deletes EnableStickers |
| EdgeDiscoverBar | 1 | [DisableEdgeDiscoverBar](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1762) | Optional (Machine + User). HubsSidebarEnabled, HubsSidebarEnabled, WebWidgetAllowed |
| CoPilotAI | 1 | [DisableCoPilotAI](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1808) | Partial (Machine + User). TurnOffWindowsCopilot policies only. Leaves files, services and Explorer alone |
| WindowsRecall | 1 | [DisableWindowsRecall](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L141) | Partial (Machine + User). Snapshot and analysis policies only. No service, task, feature or package changes |
| SpellingAndTypingFeatures | 1 | [DisableSpellingAndTypingFeatures](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1541) | Optional (User). EnableAutocorrection, EnableSpellchecking, InsightsEnabled, EnableDoubleTapSpace, EnablePredictionSpaceInsertion, EnableTextPrediction |
| OptimizeNTFS | 1 | [EnableOptimizeNTFS](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L225) | Deferred. Changes fsutil behavior and NTFS tuning |
| QuickAccessHistory | 1 | [DisableQuickAccessHistory](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1402) | Partial (User + Machine). Explorer, feeds and Meet Now values. Excludes File History. NewsAndInterests owns ShellFeedsTaskbarViewMode |
| InputPersonalization | 1 | [DisableInputPersonalization](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1172) | Optional (Machine). AllowInputPersonalization |
| WindowsAI | 1 | [DisableWindowsAI](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L8) | Deferred. Changes policies, removes AI components and restarts Explorer |
| WindowsUpdatesMode | Disabled | [SetWindowsUpdatesDisabled](https://github.com/rayenghanmi/RyTuneX/blob/369c9bb7063e9c0fa897245537a6cd620bd94104/Helpers/OptimizeSystemHelper.cs#L1017) | Deferred. Disables updates via policies, services and scheduled tasks |
