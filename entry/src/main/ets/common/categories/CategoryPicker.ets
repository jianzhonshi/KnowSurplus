import { BUILTIN_CATEGORIES, Categories, Category } from './Categories';
import { CategoryRepository } from './CategoryRepository';

@Component
export struct CategoryPicker {
  @Prop accountType: number = 0;
  @Prop selected: string = '';
  @Prop locked: boolean = false;
  onSelect: (key: string) => void = () => {};
  @State private options: Category[] = BUILTIN_CATEGORIES;
  @State private adding: boolean = false;
  @State private name: string = '';
  @State private busy: boolean = false;
  @State private error: string = '';
  private repository: CategoryRepository = new CategoryRepository();
  async aboutToAppear(): Promise<void> {
    try { this.options = await this.repository.list(); } catch (error) { this.error = (error as Error).message; }
  }
  private async add(): Promise<void> {
    if (this.busy || this.locked) return;
    this.busy = true;
    this.error = '';
    const accountType = this.accountType;
    try {
      const item = await this.repository.add(this.name, accountType);
      this.options = await this.repository.list();
      if (accountType === this.accountType) this.onSelect(item.key);
      this.name = '';
      this.adding = false;
    } catch (error) { this.error = (error as Error).message; }
    finally { this.busy = false; }
  }
  build() {
    Column({ space: 8 }) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.options.filter((item: Category) => item.accountType === this.accountType), (item: Category) => {
          Button(item.label).fontSize(13).margin({ right: 6, bottom: 8 })
            .backgroundColor(this.selected === item.key ? '#245BDB' : '#EDF2F7')
            .fontColor(this.selected === item.key ? Color.White : '#344054')
            .enabled(!this.locked && !this.busy).onClick(() => this.onSelect(item.key))
        }, (item: Category) => item.key)
        Button('＋ 自定义').fontSize(13).enabled(!this.locked && !this.busy).onClick(() => this.adding = !this.adding)
      }.width('100%')
      if (this.selected.startsWith('custom:')) {
        Text(`已选：${Categories.label(this.selected)}`).fontSize(12).width('100%').fontColor('#245BDB')
      }
      if (this.adding) {
        TextInput({ text: this.name, placeholder: '自定义分类名称（1–16字）' }).maxLength(16)
          .enabled(!this.locked && !this.busy).onChange((value: string) => this.name = value)
        Button(this.busy ? '保存中…' : '添加并选中').enabled(!this.locked && !this.busy).onClick(() => this.add())
      }
      if (this.error !== '') { Text(this.error).fontSize(12).fontColor('#B42318').width('100%') }
    }.width('100%')
  }
}
