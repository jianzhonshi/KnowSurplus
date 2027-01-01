import { Money } from '../common/utils/Money';
import { createVoiceViewModel } from '../features/voice/VoiceModule';
import { VoiceViewModel } from '../features/voice/presentation/VoiceViewModel';
import { AnalysisPanel } from '../features/analysis/presentation/AnalysisPanel';
import { HomeVoiceButton } from '../features/voice/presentation/HomeVoiceButton';
import { HomeVoiceFlow } from '../features/voice/presentation/HomeVoiceFlow';
import { HomeVoicePanel } from '../features/voice/presentation/HomeVoicePanel';
import { createAnalysisViewModel } from '../features/analysis/AnalysisModule';
import { AnalysisViewModel } from '../features/analysis/presentation/AnalysisViewModel';
import { createAssistantViewModel } from '../features/assistant/AssistantModule';
import { AssistantViewModel } from '../features/assistant/presentation/AssistantViewModel';
import AccountTable from '../common/database/tables/AccountTable';
import AccountData from '../viewmodel/AccountData';
import { DialogComponent } from '../view/DialogComponent';
import { RecurringBillsPanel } from '../features/recurring/presentation/RecurringBillsPanel';
import { ForecastPanel } from '../features/forecast/presentation/ForecastPanel';
import { createLedgerStatisticsService } from '../features/ledger/LedgerModule';
import { LedgerDate } from '../features/ledger/domain/LedgerDate';
import { LedgerStatisticsViewModel } from '../features/ledger/presentation/LedgerStatisticsViewModel';
import { LedgerHeader } from '../features/ledger/presentation/LedgerHeader';
import { LedgerMonthSummary } from '../features/ledger/presentation/LedgerMonthSummary';
import { LedgerEntryCard } from '../features/ledger/presentation/LedgerEntryCard';
import { LedgerStatisticsPanel } from '../features/ledger/presentation/LedgerStatisticsPanel';

@Entry
@Component
struct MainPage {
  @State private accounts: AccountData[] = [];
  @State private assistant: AssistantViewModel = createAssistantViewModel();
  @State private voice: VoiceViewModel = createVoiceViewModel();
  @State private homeVoice: HomeVoiceFlow = new HomeVoiceFlow(this.voice, this.assistant);
  @State private analysis: AnalysisViewModel = createAnalysisViewModel();
  @State private sheetVisible: boolean = false;
  @State private searchText: string = '';
  @State private isEdit: boolean = false;
  @State private isInsert: boolean = true;
  @State private currentIndex: number = 0;
  @State private message: string = '';
  @State private accountsLoading: boolean = false;
  @State private listError: string = '';
  @State private saving: boolean = false;
  @State private deleting: boolean = false;
  @State private newAccount: AccountData = { id: 0, accountType: 0, typeText: '', amountMinor: 0, time: '' };
  @State private statistics: LedgerStatisticsViewModel = new LedgerStatisticsViewModel(createLedgerStatisticsService());
  private table: AccountTable = new AccountTable();
  private selectedAccounts: AccountData[] = [];
  private listRevision: number = 0;
  private tabs: TabsController = new TabsController();
  private dialog: CustomDialogController = new CustomDialogController({
    builder: DialogComponent({
      isInsert: $isInsert, newAccount: $newAccount,
      confirm: (insert: boolean, account: AccountData) => this.saveAccount(insert, account)
    }),
    customStyle: true, autoCancel: false, alignment: DialogAlignment.Bottom,
    onWillDismiss: (action: DismissDialogAction) => { if (!this.saving) action.dismiss(); }
  });

  aboutToAppear(): void {
    this.assistant.restore();
    this.loadAccounts();
    this.statistics.refresh();
  }

  aboutToDisappear(): void { this.homeVoice.close(); }

  private loadAccounts(): void {
    const revision = ++this.listRevision;
    this.accountsLoading = true;
    this.listError = '';
    const value = this.searchText.trim();
    const year = this.statistics.year;
    const month = this.statistics.month;
    this.accounts = [];
    this.selectedAccounts = [];
    this.isEdit = false;
    let amountMinor = 0;
    try { if (value !== '') amountMinor = Money.parse(value); }
    catch (error) { this.listError = (error as Error).message; this.accountsLoading = false; return; }
    this.table.query(amountMinor, (accounts: AccountData[]) => {
      if (revision === this.listRevision) {
        this.accounts = accounts;
        this.accountsLoading = false;
      }
    }, value === '', year, month, (error: Error) => {
      if (revision === this.listRevision) {
        this.accountsLoading = false;
        this.listError = error.message || '账目读取失败，请重试';
      }
    });
  }

  private selectMonth(year: number, month: number): void {
    this.statistics.selectMonth(year, month);
    this.loadAccounts();
  }

  private searchAccounts(value: string): void {
    this.searchText = value;
    this.message = '';
    this.loadAccounts();
  }

  private afterSaved(account: AccountData): void {
    this.message = '';
    this.searchText = '';
    const date = LedgerDate.parse(account.time);
    if (date) this.selectMonth(date.getFullYear(), date.getMonth() + 1);
    else {
      this.statistics.refresh();
      this.loadAccounts();
    }
  }

  private async saveAccount(insert: boolean, account: AccountData): Promise<boolean> {
    if (this.saving || this.deleting) return false;
    this.saving = true;
    this.message = '';
    let success = false;
    try {
      success = await new Promise<boolean>((resolve: (value: boolean) => void): void => {
        if (insert) this.table.insertData(account, (id: number) => resolve(id > 0));
        else this.table.updateData(account, resolve);
      });
      if (!success) this.message = '保存失败，请重试；若记录已被删除，请重新新增';
    } catch (error) {
      this.message = (error as Error).message || '保存失败，请重试';
    } finally { this.saving = false; }
    if (success) {
      // A successful commit must not be reported as a failed save if only refresh fails.
      try { this.afterSaved(account); }
      catch (_) { this.message = '账目已保存，但页面刷新失败，请切换页面重新读取'; }
    }
    return success;
  }

  private editAccount(account: AccountData): void {
    if (this.saving || this.deleting) return;
    this.isInsert = false;
    this.newAccount = { id: account.id, accountType: account.accountType,
      typeText: account.typeText, amountMinor: account.amountMinor, time: account.time };
    this.dialog.open();
  }

  private createAccount(): void {
    if (this.saving || this.deleting) return;
    this.isInsert = true;
    this.newAccount = { id: 0, accountType: 0, typeText: '', amountMinor: 0, time: LedgerDate.storage(new Date()) };
    this.dialog.open();
  }

  private selectAccount(account: AccountData, selected: boolean): void {
    this.selectedAccounts = this.selectedAccounts.filter((entry: AccountData) => entry.id !== account.id);
    if (selected) this.selectedAccounts.push(account);
  }

  private async deleteSelected(): Promise<void> {
    if (this.deleting || this.saving) return;
    if (this.selectedAccounts.length === 0) { this.message = '请先勾选要删除的账目'; return; }
    this.deleting = true;
    const selected = this.selectedAccounts.slice();
    try {
      const results = await Promise.all(selected.map((account: AccountData): Promise<boolean> =>
        new Promise<boolean>((resolve: (value: boolean) => void): void => {
          this.table.deleteData(account, resolve);
        })));
      this.message = results.some((success: boolean) => !success) ? '部分账目删除失败，请刷新后重试' : '';
    } catch (error) {
      this.message = (error as Error).message || '删除失败，请刷新后重试';
    } finally {
      this.deleting = false;
      this.selectedAccounts = [];
      this.isEdit = false;
      this.loadAccounts();
      this.statistics.refresh();
    }
  }

  private pickMonth(): void {
    this.getUIContext().showDatePickerDialog({
      start: new Date(2000, 0, 1), end: new Date(2100, 11, 31),
      selected: new Date(this.statistics.year, this.statistics.month - 1, 1),
      onDateAccept: (date: Date) => this.selectMonth(date.getFullYear(), date.getMonth() + 1)
    });
  }

  @Builder
  private assistantSheet() {
    AnalysisPanel({ model: this.analysis })
  }

  @Builder
  private tab(title: string, index: number, icon: string, selectedIcon: string) {
    Column({ space: 4 }) {
      Image($rawfile(this.currentIndex === index ? selectedIcon : icon)).width(24).height(24)
      Text(title).fontSize(10).fontColor(this.currentIndex === index ? '#245BDB' : '#667085')
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
    .onClick(() => this.tabs.changeIndex(index))
  }

  build() {
    Tabs({ barPosition: BarPosition.End, controller: this.tabs }) {
      TabContent() {
        Stack() {
          Column({ space: 8 }) {
            LedgerHeader({ onEdit: () => {
              if (this.saving || this.deleting || this.accountsLoading) return;
              this.selectedAccounts = [];
              this.isEdit = !this.isEdit;
            } })
            Column() {
              LedgerMonthSummary({ summary: this.statistics.statistics.summary, busy: this.statistics.busy,
                onPickMonth: () => this.pickMonth() })
            }.width('100%').padding({ left: 12, right: 12 })
            Search({ value: this.searchText, placeholder: '按金额搜索' })
              .searchButton('搜索').height(44).backgroundColor(Color.White).borderRadius(22)
              .onChange((value: string) => this.searchText = value)
              .onSubmit((value: string) => this.searchAccounts(value))
              .margin({ left: 12, right: 12, top: 4 })
            if (this.statistics.errorMessage !== '') {
              Text(this.statistics.errorMessage).fontSize(12).fontColor('#B42318')
            }
            if (this.message !== '') { Text(this.message).fontSize(12).fontColor('#B42318') }
            Row() {
              Text('当月账目').fontSize(12).fontColor('#98A2B3')
              Blank()
              if (this.isEdit) {
                Text('勾选后删除').fontSize(12).fontColor('#667085')
              }
            }.width('100%').padding({ left: 18, right: 18, top: 2 })
            Row() {
              List() {
                if (this.accountsLoading) {
                  ListItem() { Text('正在读取账目…').fontColor('#667085').padding(24) }
                } else if (this.listError !== '') {
                  ListItem() {
                    Column({ space: 12 }) {
                      Text(this.listError).fontColor('#B42318').fontSize(13)
                      Button('重新读取').onClick(() => this.loadAccounts())
                    }.width('100%').padding(24)
                  }
                } else if (this.accounts.length === 0) {
                  ListItem() {
                    Text(this.searchText.trim() === '' ? '当月暂无账目，点击“+”开始记账' : '当月没有符合该金额的账目')
                      .fontColor('#667085').fontSize(14).padding(24)
                  }
                }
                ForEach(this.accounts, (account: AccountData) => {
                  ListItem() {
                    LedgerEntryCard({ account: account, editing: this.isEdit,
                      onEdit: () => this.editAccount(account),
                      onSelect: (selected: boolean) => this.selectAccount(account, selected) })
                  }
                }, (account: AccountData) => `${account.id}:${account.time}:${account.amountMinor}:${account.typeText}`)
              }.width('100%').borderRadius(18).backgroundColor(Color.White).clip(true)
              // Keep the final entry reachable above the floating button without shrinking the list viewport.
              .contentEndOffset(72)
            }.width('100%').layoutWeight(1).alignItems(VerticalAlign.Top)
            .padding({ left: 12, right: 12 })
          }.width('100%').height('100%')
          if (this.homeVoice.visible) {
            HomeVoicePanel({ flow: this.homeVoice, voice: this.voice, model: this.assistant,
              onSaved: () => { this.loadAccounts(); this.statistics.refresh(); } })
              .width('94%').height('56%').position({ x: '3%', y: '20%' })
          }
          HomeVoiceButton({ voice: this.voice, locked: this.isEdit || this.saving || this.deleting || this.assistant.busy,
            onBegin: () => this.homeVoice.begin(), onRelease: () => this.homeVoice.release() })
            .position({ x: '80%', y: '78%' })
          Button() { Image($rawfile(this.isEdit ? 'delete.png' : 'add.png')).width(48).height(48) }
            .width(48).height(48).backgroundColor(this.isEdit ? '#D04A35' : '#245BDB')
            .position({ x: '80%', y: '90%' }).enabled(!this.saving && !this.deleting)
            .onClick(() => { if (this.isEdit) this.deleteSelected(); else this.createAccount(); })
        }.width('100%').height('100%')
      }.tabBar(this.tab('记账', 0, 'ic_01_off.svg', 'ic_01_on.svg'))
      TabContent() {
        if (this.currentIndex === 1) {
          Column() {
            Button('AI 消费分析').fontSize(13).margin(8).onClick(() => this.sheetVisible = true)
            Column() {
              LedgerStatisticsPanel({ model: this.statistics, onPickMonth: () => this.pickMonth() })
            }.width('100%').layoutWeight(1)
          }.width('100%').height('100%')
        }
      }.tabBar(this.tab('统计', 1, 'ic_02_off.svg', 'ic_02_on.svg'))
      TabContent() { if (this.currentIndex === 2) { RecurringBillsPanel() } }
        .tabBar(this.tab('周期账单', 2, 'ic_01_off.svg', 'ic_01_on.svg'))
      TabContent() { if (this.currentIndex === 3) { ForecastPanel() } }
        .tabBar(this.tab('支出预测', 3, 'ic_02_off.svg', 'ic_02_on.svg'))
    }.width('100%').height('100%').vertical(false).scrollable(false).backgroundColor('#F1F3F5')
    .padding({ bottom: 28 }).divider({ strokeWidth: 0.5, color: '#0D182431' })
    .bindSheet($$this.sheetVisible, this.assistantSheet, { height: SheetSize.LARGE, showClose: true,
      onWillDismiss: (action: DismissSheetAction) => { if (!this.assistant.busy) action.dismiss(); },
      onDisappear: () => { this.loadAccounts(); this.statistics.refresh(); } })
    .onChange((index: number) => {
      this.homeVoice.close();
      this.currentIndex = index;
      if (index === 0 || index === 1) {
        this.searchText = '';
        this.loadAccounts();
        this.statistics.refresh();
      }
    })
  }
}
