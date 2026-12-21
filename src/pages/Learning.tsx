import { useEffect, useMemo, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { ArrowLeft, BookOpen, CheckCircle2, Circle, Clock3, Loader2, LockKeyhole } from 'lucide-react';
import { getSupabase } from '../lib/supabaseClient';

type PathRow = { id: string; title: string; description: string; sort_order: number };
type ModuleRow = { id: string; path_id: string; title: string; description: string; sort_order: number };
type LessonRow = { id: string; module_id: string; title: string; summary: string; body: string; sort_order: number; estimated_minutes: number };
type ExerciseRow = { id: string; lesson_id: string; prompt: string; explanation: string; sort_order: number };
type OptionRow = { id: string; exercise_id: string; option_text: string; sort_order: number };
type ProgressRow = { lesson_id: string; completed_at: string | null; last_score: number | null };

export default function Learning() {
  const { lessonId } = useParams();
  const client = getSupabase();
  const [paths, setPaths] = useState<PathRow[]>([]);
  const [modules, setModules] = useState<ModuleRow[]>([]);
  const [lessons, setLessons] = useState<LessonRow[]>([]);
  const [exercises, setExercises] = useState<ExerciseRow[]>([]);
  const [options, setOptions] = useState<OptionRow[]>([]);
  const [progress, setProgress] = useState<ProgressRow[]>([]);
  const [answers, setAnswers] = useState<Record<string, string>>({});
  const [feedback, setFeedback] = useState<Record<string, string>>({});
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    let active = true;
    async function load() {
      if (!client) {
        setError('Learning content is not connected yet. Please try again later.');
        setLoading(false);
        return;
      }
      setLoading(true);
      setError('');
      const [pathResult, moduleResult, lessonResult] = await Promise.all([
        client.from('learning_paths').select('id,title,description,sort_order').eq('is_published', true).order('sort_order'),
        client.from('learning_modules').select('id,path_id,title,description,sort_order').eq('is_published', true).order('sort_order'),
        client.from('lessons').select('id,module_id,title,summary,body,sort_order,estimated_minutes').eq('is_published', true).order('sort_order')
      ]);
      const firstError = pathResult.error || moduleResult.error || lessonResult.error;
      if (firstError) {
        if (active) {
          setError(firstError.message.includes('does not exist')
            ? 'The learning database has not been installed yet.'
            : 'We could not load lessons. Please refresh and try again.');
          setLoading(false);
        }
        return;
      }
      if (!active) return;
      setPaths(pathResult.data || []);
      setModules(moduleResult.data || []);
      setLessons(lessonResult.data || []);

      const lessonIds = (lessonResult.data || []).map((row: LessonRow) => row.id);
      if (lessonIds.length) {
        const exerciseResult = await client.from('exercises')
          .select('id,lesson_id,prompt,explanation,sort_order')
          .in('lesson_id', lessonIds).eq('is_published', true).order('sort_order');
        if (exerciseResult.error) throw exerciseResult.error;
        const exerciseRows = (exerciseResult.data || []) as ExerciseRow[];
        setExercises(exerciseRows);
        if (exerciseRows.length) {
          const optionResult = await client.from('exercise_options')
            .select('id,exercise_id,option_text,sort_order')
            .in('exercise_id', exerciseRows.map(row => row.id)).order('sort_order');
          if (optionResult.error) throw optionResult.error;
          setOptions((optionResult.data || []) as OptionRow[]);
        }
      }

      const { data: sessionData } = await client.auth.getSession();
      if (sessionData.session?.user) {
        const progressResult = await client.from('lesson_progress')
          .select('lesson_id,completed_at,last_score')
          .eq('user_id', sessionData.session.user.id);
        if (!progressResult.error) setProgress((progressResult.data || []) as ProgressRow[]);
      }
      if (active) setLoading(false);
    }
    load().catch((err) => {
      console.error('Learning page load failed:', err);
      if (active) {
        setError('A problem occurred while loading the learning material.');
        setLoading(false);
      }
    });
    return () => { active = false; };
  }, [client]);

  const selectedLesson = useMemo(
    () => lessons.find(lesson => lesson.id === lessonId),
    [lessons, lessonId]
  );
  const selectedExercises = exercises.filter(exercise => exercise.lesson_id === lessonId);
  const completedIds = new Set(progress.filter(row => row.completed_at).map(row => row.lesson_id));

  async function submitAnswer(exercise: ExerciseRow) {
    const optionId = answers[exercise.id];
    if (!client || !optionId) return;
    const { data, error: answerError } = await client.functions.invoke('check-exercise-answer', {
      body: { exercise_id: exercise.id, option_id: optionId }
    });
    if (answerError) {
      setFeedback(current => ({ ...current, [exercise.id]: 'Could not check this answer. Please try again.' }));
      return;
    }
    setFeedback(current => ({
      ...current,
      [exercise.id]: data?.correct === true
        ? (exercise.explanation || 'Correct. Well done!')
        : 'Not quite. Review the lesson and try again.'
    }));
  }

  async function completeLesson() {
    if (!client || !selectedLesson) return;
    const { data: sessionData } = await client.auth.getSession();
    const user = sessionData.session?.user;
    if (!user) {
      setError('Sign in to save your learning progress. You can still read lessons without an account.');
      return;
    }
    const { error: saveError } = await client.from('lesson_progress').upsert({
      user_id: user.id,
      lesson_id: selectedLesson.id,
      completed_at: new Date().toISOString(),
      updated_at: new Date().toISOString()
    });
    if (saveError) {
      setError('Your lesson was read, but progress could not be saved.');
      return;
    }
    setProgress(current => [
      ...current.filter(row => row.lesson_id !== selectedLesson.id),
      { lesson_id: selectedLesson.id, completed_at: new Date().toISOString(), last_score: null }
    ]);
  }

  if (loading) return <div className="min-h-[50vh] flex items-center justify-center text-heritage-brown"><Loader2 className="animate-spin mr-2" /> Loading learning paths…</div>;

  return (
    <main className="min-h-screen bg-heritage-cream text-heritage-brown px-4 py-28">
      <div className="max-w-5xl mx-auto">
        <Link to="/learn" className="inline-flex items-center gap-2 text-sm font-semibold text-heritage-terracotta mb-7">
          <ArrowLeft size={16} /> All learning paths
        </Link>
        <header className="mb-10">
          <p className="text-xs uppercase tracking-[0.2em] text-heritage-terracotta font-bold mb-2">BAKENYE • LEARN</p>
          <h1 className="font-serif text-4xl md:text-5xl font-bold mb-3">Learn Lukenye</h1>
          <p className="max-w-2xl text-sm md:text-base text-heritage-brown/70">
            Follow structured learning paths, practise with short exercises and save your progress when signed in.
          </p>
        </header>

        {error && <div role="alert" className="mb-6 rounded-xl border border-amber-300 bg-amber-50 p-4 text-sm text-amber-900">{error}</div>}

        {selectedLesson ? (
          <article className="rounded-3xl bg-white p-6 md:p-10 shadow-sm border border-heritage-brown/10">
            <div className="flex items-center gap-2 text-xs text-heritage-brown/60 mb-4"><Clock3 size={15} /> {selectedLesson.estimated_minutes} min lesson</div>
            <h2 className="font-serif text-3xl font-bold mb-3">{selectedLesson.title}</h2>
            <p className="text-heritage-brown/70 mb-8">{selectedLesson.summary}</p>
            <div className="prose max-w-none whitespace-pre-wrap leading-8 text-heritage-brown">{selectedLesson.body}</div>

            {selectedExercises.length > 0 && (
              <section className="mt-10 border-t border-heritage-brown/10 pt-8">
                <h3 className="font-serif text-2xl font-bold mb-6">Check your understanding</h3>
                <div className="space-y-6">
                  {selectedExercises.map((exercise, index) => (
                    <div key={exercise.id} className="rounded-2xl bg-heritage-cream/70 p-5">
                      <p className="font-bold mb-4">{index + 1}. {exercise.prompt}</p>
                      <div className="grid gap-2">
                        {options.filter(option => option.exercise_id === exercise.id).map(option => (
                          <label key={option.id} className="flex items-center gap-3 rounded-xl bg-white p-3 cursor-pointer border border-heritage-brown/10">
                            <input type="radio" name={exercise.id} checked={answers[exercise.id] === option.id}
                              onChange={() => setAnswers(current => ({ ...current, [exercise.id]: option.id }))} />
                            <span className="text-sm">{option.option_text}</span>
                          </label>
                        ))}
                      </div>
                      <button onClick={() => submitAnswer(exercise)} disabled={!answers[exercise.id]}
                        className="mt-4 rounded-lg bg-heritage-brown px-4 py-2 text-white text-sm disabled:opacity-40">
                        Check answer
                      </button>
                      {feedback[exercise.id] && <p role="status" className="mt-3 text-sm font-medium">{feedback[exercise.id]}</p>}
                    </div>
                  ))}
                </div>
              </section>
            )}

            <div className="mt-10 flex flex-wrap items-center justify-between gap-4 border-t border-heritage-brown/10 pt-6">
              <span className="text-sm text-heritage-brown/60">{completedIds.has(selectedLesson.id) ? 'Lesson completed' : 'Mark this lesson complete when you finish.'}</span>
              <button onClick={completeLesson} disabled={completedIds.has(selectedLesson.id)}
                className="rounded-xl bg-heritage-terracotta px-5 py-3 text-white text-sm font-bold disabled:opacity-50">
                {completedIds.has(selectedLesson.id) ? 'Completed' : 'Mark complete'}
              </button>
            </div>
          </article>
        ) : (
          <div className="space-y-8">
            {paths.length === 0 && !error && (
              <div className="rounded-3xl border border-dashed border-heritage-brown/20 bg-white p-10 text-center">
                <BookOpen size={34} className="mx-auto mb-4 text-heritage-terracotta" />
                <h2 className="font-serif text-2xl font-bold mb-2">Learning paths are being prepared</h2>
                <p className="text-sm text-heritage-brown/65">Verified Lukenye lessons will appear here when published by the language team.</p>
              </div>
            )}
            {paths.map(path => (
              <section key={path.id} className="rounded-3xl bg-white p-6 md:p-8 border border-heritage-brown/10 shadow-sm">
                <h2 className="font-serif text-2xl font-bold mb-2">{path.title}</h2>
                <p className="text-sm text-heritage-brown/65 mb-6">{path.description}</p>
                <div className="space-y-5">
                  {modules.filter(module => module.path_id === path.id).map(module => (
                    <div key={module.id} className="border-t border-heritage-brown/10 pt-5">
                      <h3 className="font-bold mb-3">{module.title}</h3>
                      {module.description && <p className="text-sm text-heritage-brown/60 mb-3">{module.description}</p>}
                      <div className="grid sm:grid-cols-2 gap-3">
                        {lessons.filter(lesson => lesson.module_id === module.id).map(lesson => (
                          <Link key={lesson.id} to={`/learn/${lesson.id}`}
                            className="flex items-start gap-3 rounded-xl border border-heritage-brown/10 p-4 hover:border-heritage-terracotta/50 transition-colors">
                            {completedIds.has(lesson.id) ? <CheckCircle2 className="text-emerald-600 shrink-0" /> : <Circle className="text-heritage-brown/30 shrink-0" />}
                            <span><strong className="block text-sm">{lesson.title}</strong><small className="text-heritage-brown/55">{lesson.estimated_minutes} min</small></span>
                          </Link>
                        ))}
                      </div>
                    </div>
                  ))}
                </div>
              </section>
            ))}
          </div>
        )}
        <div className="mt-8 flex items-center gap-2 text-xs text-heritage-brown/50"><LockKeyhole size={14} /> Reading is public. Sign-in is only needed to save progress.</div>
      </div>
    </main>
  );
}
