import { useEffect, useState, type FormEvent } from 'react';
import { BookOpen, Plus, RefreshCw, Save } from 'lucide-react';
import { getSupabase } from '../../../lib/supabaseClient';

type Course = { id: string; title: string; slug: string; description: string; level: string; is_published: boolean };
type Lesson = { id: string; title: string; slug: string; summary: string; body: string; is_published: boolean };
type Exercise = { id: string; prompt: string; exercise_type: 'text' | 'multiple_choice'; options: string[]; explanation: string };

const emptyCourse = { title: '', slug: '', description: '', level: 'beginner', is_published: false };
const emptyLesson = { title: '', slug: '', summary: '', body: '', is_published: false };
const emptyExercise = { prompt: '', exercise_type: 'text' as 'text' | 'multiple_choice', options: '', explanation: '' };
const field = 'w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 text-sm text-slate-900';

export default function LearningView() {
  const [courses, setCourses] = useState<Course[]>([]);
  const [lessons, setLessons] = useState<Lesson[]>([]);
  const [exercises, setExercises] = useState<Exercise[]>([]);
  const [courseForm, setCourseForm] = useState(emptyCourse);
  const [lessonForm, setLessonForm] = useState(emptyLesson);
  const [exerciseForm, setExerciseForm] = useState(emptyExercise);
  const [selectedCourse, setSelectedCourse] = useState('');
  const [selectedLesson, setSelectedLesson] = useState('');
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');

  async function load(preferredCourseId?: string) {
    const client = getSupabase();
    if (!client) { setMessage('Connect Supabase before creating learning content.'); return; }
    setBusy(true);
    const { data, error } = await client.from('learning_courses')
      .select('id,title,slug,description,level,is_published').order('sort_order');
    if (error) setMessage(error.message);
    else {
      const list = (data || []) as Course[];
      setCourses(list);
      const currentCourseId = preferredCourseId || selectedCourse;
      if (!currentCourseId || !list.some(course => course.id === currentCourseId)) {
        setSelectedCourse(list[0]?.id || '');
      } else if (preferredCourseId) {
        setSelectedCourse(preferredCourseId);
      }
      setMessage('');
    }
    setBusy(false);
  }

  async function refreshLessons(courseId: string) {
    const client = getSupabase();
    if (!client || !courseId) { setLessons([]); setSelectedLesson(''); return; }
    const { data, error } = await client.from('learning_lessons')
      .select('id,title,slug,summary,body,is_published').eq('course_id', courseId).order('sort_order');
    if (error) { setMessage(error.message); return; }
    const list = (data || []) as Lesson[];
    setLessons(list);
    if (!selectedLesson || !list.some(lesson => lesson.id === selectedLesson)) {
      setSelectedLesson(list[0]?.id || '');
    }
  }

  async function refreshExercises(lessonId: string) {
    const client = getSupabase();
    if (!client || !lessonId) { setExercises([]); return; }
    const { data, error } = await client.from('learning_exercises')
      .select('id,prompt,exercise_type,options,explanation').eq('lesson_id', lessonId).order('sort_order');
    if (error) setMessage(error.message);
    else setExercises((data || []) as Exercise[]);
  }

  useEffect(() => { void load(); }, []);
  useEffect(() => {
    let cancelled = false;
    async function run() {
      if (!selectedCourse) { setLessons([]); setSelectedLesson(''); return; }
      await refreshLessons(selectedCourse);
      if (cancelled) return;
    }
    void run();
    return () => { cancelled = true; };
  }, [selectedCourse]);
  useEffect(() => { void refreshExercises(selectedLesson); }, [selectedLesson]);

  async function createCourse(e: FormEvent) {
    e.preventDefault();
    const client = getSupabase();
    if (!client) return;
    setBusy(true); setMessage('');
    const slug = courseForm.slug.trim().toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    const { data, error } = await client.from('learning_courses').insert({ ...courseForm, slug }).select('id').single();
    setBusy(false);
    if (error) setMessage(error.message);
    else {
      setCourseForm(emptyCourse); setSelectedCourse(data.id); setMessage('Course saved.');
      await load(data.id);
    }
  }

  async function createLesson(e: FormEvent) {
    e.preventDefault();
    const client = getSupabase();
    if (!client || !selectedCourse) return;
    setBusy(true); setMessage('');
    const slug = lessonForm.slug.trim().toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    const { data, error } = await client.from('learning_lessons').insert({
      ...lessonForm, slug, course_id: selectedCourse, estimated_minutes: 5
    }).select('id').single();
    setBusy(false);
    if (error) setMessage(error.message);
    else {
      setLessonForm(emptyLesson); setMessage('Lesson saved.');
      await refreshLessons(selectedCourse);
      if (data?.id) setSelectedLesson(data.id);
    }
  }

  async function createExercise(e: FormEvent) {
    e.preventDefault();
    const client = getSupabase();
    if (!client || !selectedLesson) return;
    const options = exerciseForm.exercise_type === 'multiple_choice'
      ? exerciseForm.options.split('\n').map(option => option.trim()).filter(Boolean)
      : [];
    if (exerciseForm.exercise_type === 'multiple_choice' && options.length < 2) {
      setMessage('Add at least two answer choices, one per line.');
      return;
    }
    setBusy(true); setMessage('');
    const { error } = await client.from('learning_exercises').insert({
      lesson_id: selectedLesson, prompt: exerciseForm.prompt.trim(),
      exercise_type: exerciseForm.exercise_type, options,
      explanation: exerciseForm.explanation.trim(), sort_order: exercises.length
    });
    setBusy(false);
    if (error) setMessage(error.message);
    else {
      setExerciseForm(emptyExercise); setMessage('Practice activity saved.');
      await refreshExercises(selectedLesson);
    }
  }

  return <section className="space-y-6">
    <header className="flex flex-wrap items-center justify-between gap-3">
      <div><h1 className="text-2xl font-bold">Learning content</h1><p className="mt-1 text-sm text-slate-500">Create courses, lessons and practice activities. Publish only language content checked by a Lukenye authority.</p></div>
      <button onClick={() => void load()} className="inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm"><RefreshCw size={15}/> Refresh</button>
    </header>
    {message && <p role="status" className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">{message}</p>}
    <div className="grid gap-6 lg:grid-cols-2">
      <form onSubmit={createCourse} className="space-y-3 rounded-xl border bg-white p-5">
        <h2 className="flex items-center gap-2 font-bold"><BookOpen size={18}/> New course</h2>
        <input className={field} placeholder="Course title" required value={courseForm.title} onChange={e => setCourseForm(v => ({ ...v, title: e.target.value }))}/>
        <input className={field} placeholder="URL slug (e.g. greetings)" required value={courseForm.slug} onChange={e => setCourseForm(v => ({ ...v, slug: e.target.value }))}/>
        <textarea className={field} placeholder="Short description" rows={3} value={courseForm.description} onChange={e => setCourseForm(v => ({ ...v, description: e.target.value }))}/>
        <select className={field} value={courseForm.level} onChange={e => setCourseForm(v => ({ ...v, level: e.target.value }))}><option value="beginner">Beginner</option><option value="intermediate">Intermediate</option><option value="advanced">Advanced</option></select>
        <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={courseForm.is_published} onChange={e => setCourseForm(v => ({ ...v, is_published: e.target.checked }))}/> Publish course</label>
        <button disabled={busy} className="inline-flex items-center gap-2 rounded-lg bg-indigo-600 px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-50"><Plus size={16}/> Save course</button>
      </form>
      <form onSubmit={createLesson} className="space-y-3 rounded-xl border bg-white p-5">
        <h2 className="font-bold">New lesson</h2>
        <select className={field} value={selectedCourse} onChange={e => setSelectedCourse(e.target.value)} required><option value="">Choose a course</option>{courses.map(c => <option key={c.id} value={c.id}>{c.title}</option>)}</select>
        <input className={field} placeholder="Lesson title" required value={lessonForm.title} onChange={e => setLessonForm(v => ({ ...v, title: e.target.value }))}/>
        <input className={field} placeholder="URL slug" required value={lessonForm.slug} onChange={e => setLessonForm(v => ({ ...v, slug: e.target.value }))}/>
        <input className={field} placeholder="Short summary" value={lessonForm.summary} onChange={e => setLessonForm(v => ({ ...v, summary: e.target.value }))}/>
        <textarea className={field} placeholder="Verified lesson text. Do not invent translations." rows={7} required value={lessonForm.body} onChange={e => setLessonForm(v => ({ ...v, body: e.target.value }))}/>
        <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={lessonForm.is_published} onChange={e => setLessonForm(v => ({ ...v, is_published: e.target.checked }))}/> Publish lesson</label>
        <button disabled={busy || !selectedCourse} className="inline-flex items-center gap-2 rounded-lg bg-indigo-600 px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-50"><Save size={16}/> Save lesson</button>
      </form>
    </div>
    <div className="rounded-xl border bg-white p-5">
      <h2 className="mb-3 font-bold">Existing courses</h2>
      {courses.length === 0 ? <p className="text-sm text-slate-500">No courses yet.</p> : <ul className="divide-y">{courses.map(c => <li key={c.id} className="flex items-center justify-between gap-3 py-3"><div><p className="font-semibold">{c.title}</p><p className="text-xs text-slate-500">{c.level} · {c.slug}</p></div><span className={`rounded-full px-2 py-1 text-xs ${c.is_published ? 'bg-emerald-50 text-emerald-700' : 'bg-slate-100 text-slate-600'}`}>{c.is_published ? 'Published' : 'Draft'}</span></li>)}</ul>}
    </div>
    <div className="rounded-xl border bg-white p-5">
      <h2 className="mb-3 font-bold">Practice activities</h2>
      <form onSubmit={createExercise} className="mb-5 grid gap-3">
        <select className={field} value={selectedLesson} onChange={e => setSelectedLesson(e.target.value)} required><option value="">Choose a lesson</option>{lessons.map(l => <option key={l.id} value={l.id}>{l.title}</option>)}</select>
        <input className={field} placeholder="Practice question" required value={exerciseForm.prompt} onChange={e => setExerciseForm(v => ({ ...v, prompt: e.target.value }))}/>
        <select className={field} value={exerciseForm.exercise_type} onChange={e => setExerciseForm(v => ({ ...v, exercise_type: e.target.value as 'text' | 'multiple_choice' }))}><option value="text">Written response</option><option value="multiple_choice">Multiple choice</option></select>
        {exerciseForm.exercise_type === 'multiple_choice' && <textarea className={field} placeholder="Answer choices — one per line" rows={4} value={exerciseForm.options} onChange={e => setExerciseForm(v => ({ ...v, options: e.target.value }))}/>}
        <textarea className={field} placeholder="Verified explanation or guidance shown after practice" rows={3} value={exerciseForm.explanation} onChange={e => setExerciseForm(v => ({ ...v, explanation: e.target.value }))}/>
        <button disabled={busy || !selectedLesson} className="inline-flex items-center gap-2 justify-self-start rounded-lg bg-indigo-600 px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-50"><Plus size={16}/> Save practice activity</button>
      </form>
      <p className="mb-3 text-xs text-slate-500">Practice activities are not automatically graded yet. Add explanations reviewed by a language authority.</p>
      {exercises.length === 0 ? <p className="text-sm text-slate-500">No activities for this lesson yet.</p> : <ul className="divide-y">{exercises.map(ex => <li key={ex.id} className="py-3"><p className="font-medium">{ex.prompt}</p><p className="text-xs text-slate-500">{ex.exercise_type === 'multiple_choice' ? `${ex.options?.length || 0} choices` : 'Written response'}</p></li>)}</ul>}
    </div>
    {selectedCourse && <div className="rounded-xl border bg-white p-5"><h2 className="mb-3 font-bold">Lessons in selected course</h2>{lessons.length === 0 ? <p className="text-sm text-slate-500">No lessons yet.</p> : <ul className="divide-y">{lessons.map(l => <li key={l.id} className="flex justify-between gap-3 py-3"><span className="font-medium">{l.title}</span><span className="text-xs text-slate-500">{l.is_published ? 'Published' : 'Draft'}</span></li>)}</ul>}</div>}
  </section>;
}
