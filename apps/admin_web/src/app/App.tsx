import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { BrowserRouter, Route, Routes } from 'react-router-dom';
import { AuthProvider } from '../lib/auth';
import { Layout } from './Layout';
import { RequireAdmin, RequireCap } from './guards';
import { LoginPage } from '../features/auth/LoginPage';
import { DashboardPage } from '../features/dashboard/DashboardPage';
import { StreamsPage } from '../features/streams/StreamsPage';
import { StreamDetailPage } from '../features/streams/StreamDetailPage';
import { SyllabusPage } from '../features/syllabus/SyllabusPage';
import { SourcesPage } from '../features/sources/SourcesPage';
import { QuestionsPage } from '../features/questions/QuestionsPage';
import { QuestionEditorPage } from '../features/questions/QuestionEditorPage';
import { PyqPage } from '../features/pyq/PyqPage';
import { ImportPage } from '../features/imports/ImportPage';
import { ResearchPage } from '../features/research/ResearchPage';
import { NotesPage } from '../features/notes/NotesPage';
import { NoteEditorPage } from '../features/notes/NoteEditorPage';
import { StudentsPage } from '../features/students/StudentsPage';
import { ReportsPage } from '../features/reports/ReportsPage';
import { AttemptsPage } from '../features/attempts/AttemptsPage';
import { AuditPage } from '../features/audit/AuditPage';
import { SettingsPage } from '../features/settings/SettingsPage';
import { AiPage } from '../features/ai/AiPage';

export const queryClient = new QueryClient({
  defaultOptions: { queries: { retry: 1, staleTime: 15_000, refetchOnWindowFocus: false } },
});

export function App() {
  return (
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <BrowserRouter>
          <AppRoutes />
        </BrowserRouter>
      </AuthProvider>
    </QueryClientProvider>
  );
}

export function AppRoutes() {
  return (
    <Routes>
      <Route path="/login" element={<LoginPage />} />
      <Route element={<RequireAdmin><Layout /></RequireAdmin>}>
        <Route index element={<DashboardPage />} />
        <Route path="streams" element={<RequireCap cap="readContent"><StreamsPage /></RequireCap>} />
        <Route path="streams/:id" element={<RequireCap cap="readContent"><StreamDetailPage /></RequireCap>} />
        <Route path="syllabus" element={<RequireCap cap="readContent"><SyllabusPage /></RequireCap>} />
        <Route path="sources" element={<RequireCap cap="readContent"><SourcesPage /></RequireCap>} />
        <Route path="questions" element={<RequireCap cap="readContent"><QuestionsPage /></RequireCap>} />
        <Route path="questions/:id" element={<RequireCap cap="readContent"><QuestionEditorPage /></RequireCap>} />
        <Route path="pyq" element={<RequireCap cap="readContent"><PyqPage /></RequireCap>} />
        <Route path="ai" element={<RequireCap cap="editContent"><AiPage /></RequireCap>} />
        <Route path="import" element={<RequireCap cap="editContent"><ImportPage /></RequireCap>} />
        <Route path="research" element={<RequireCap cap="readContent"><ResearchPage /></RequireCap>} />
        <Route path="notes" element={<RequireCap cap="readContent"><NotesPage /></RequireCap>} />
        <Route path="notes/:id" element={<RequireCap cap="readContent"><NoteEditorPage /></RequireCap>} />
        <Route path="students" element={<RequireCap cap="support"><StudentsPage /></RequireCap>} />
        <Route path="reports" element={<ReportsPage />} />
        <Route path="attempts" element={<AttemptsPage />} />
        <Route path="audit" element={<RequireCap cap="superAdmin"><AuditPage /></RequireCap>} />
        <Route path="settings" element={<RequireCap cap="superAdmin"><SettingsPage /></RequireCap>} />
        <Route path="*" element={<p>Page not found.</p>} />
      </Route>
    </Routes>
  );
}
