import AccountData from '../../../viewmodel/AccountData';
import { AssistantConnection } from '../../assistant/domain/AssistantModels';

export interface AnalysisPlan {
  kind: string; startDate: string; endDate: string; category: string; accountType: number;
  minMinor: number; maxMinor: number; minOperator: string; maxOperator: string; clarification: string;
}
export interface AnalysisCategory { category: string; accountType: number; amountMinor: number; count: number; }
export interface AnalysisMonth { period: string; incomeMinor: number; expenseMinor: number; count: number; }
export interface AnalysisFacts {
  plan: AnalysisPlan; count: number; incomeMinor: number; expenseMinor: number;
  categories: AnalysisCategory[]; months: AnalysisMonth[];
}
export interface AnalysisReport extends AnalysisFacts { records: AccountData[]; truncated: boolean; invalidCount: number; }
export interface AnalysisItem { code: string; text: string; }
export interface AnalysisExplanation { mode: string; observations: AnalysisItem[]; suggestions: AnalysisItem[]; }
export interface AnalysisGateway {
  plan(question: string, reference: string, id: string, connection: AssistantConnection): Promise<AnalysisPlan>;
  explain(question: string, reference: string, id: string, facts: AnalysisFacts, connection: AssistantConnection): Promise<AnalysisExplanation>;
}
export interface AnalysisRepository { read(plan: AnalysisPlan): Promise<AnalysisReport>; }
export interface AnalysisSettings { loadConnection(): Promise<AssistantConnection>; }
