import { getSupabase } from './supabaseClient';

export type LearningCourse = {
  id: string; slug: string; title: string; description: string;
  level: 'beginner' | 'intermediate' | 'advanced'; sort_order: number;
};
export type LearningLesson = {
  id: string; course_id: string; slug: string; title: string;
  summary: string; body: string; sort_order: number; estimated_minutes: number;
};
export type LearningExercise = {
  id: string; lesson_id: string; prompt: string;
  exercise_type: 'text' | 'multiple_choice'; options: string[];
  explanation: string; sort_order: number;
};
export type LessonProgress = {
  lesson_id: string; status: 'in_progress' | 'completed';
  score: number | null; completed_at: string | null;
};

export async function listLearningCourses() {
  const client = getSupabase();
  if (!client) return { data: [] as LearningCourse[], error: 'Learning backend is not configured.' };
  const { data, error } = await client.from('learning_courses')
    .select('id,slug,title,description,level,sort_order')
    .eq('is_published', true).order('sort_order');
  return { data: (data || []) as LearningCourse[], error: error?.message || null };
}

export async function listCourseLessons(courseId: string) {
  const client = getSupabase();
  if (!client) return { data: [] as LearningLesson[], error: 'Learning backend is not configured.' };
  const { data, error } = await client.from('learning_lessons')
    .select('id,course_id,slug,title,summary,body,sort_order,estimated_minutes')
    .eq('course_id', courseId).eq('is_published', true).order('sort_order');
  return { data: (data || []) as LearningLesson[], error: error?.message || null };
}

export async function listLessonExercises(lessonId: string) {
  const client = getSupabase();
  if (!client) return { data: [] as LearningExercise[], error: 'Learning backend is not configured.' };
  const { data, error } = await client.from('learning_exercises')
    .select('id,lesson_id,prompt,exercise_type,options,explanation,sort_order')
    .eq('lesson_id', lessonId).order('sort_order');
  return { data: (data || []) as LearningExercise[], error: error?.message || null };
}

export async function listMyLearningProgress() {
  const client = getSupabase();
  if (!client) return { data: [] as LessonProgress[], error: null };
  const { data: { user }, error: authError } = await client.auth.getUser();
  if (authError || !user) return { data: [] as LessonProgress[], error: null };
  const { data, error } = await client.from('learning_progress')
    .select('lesson_id,status,score,completed_at');
  return { data: (data || []) as LessonProgress[], error: error?.message || null };
}

export async function saveLessonProgress(lessonId: string, status: 'in_progress' | 'completed', score?: number) {
  const client = getSupabase();
  if (!client) return { error: 'Sign in and configure the learning backend to save progress.' };
  const { data: { user }, error: authError } = await client.auth.getUser();
  if (authError || !user) return { error: 'Sign in to save your learning progress.' };
  const { error } = await client.from('learning_progress').upsert({
    user_id: user.id, lesson_id: lessonId, status,
    score: score ?? null, completed_at: status === 'completed' ? new Date().toISOString() : null,
    updated_at: new Date().toISOString()
  }, { onConflict: 'user_id,lesson_id' });
  return { error: error?.message || null };
}
