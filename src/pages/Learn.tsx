import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { BookOpen, CheckCircle2, Clock3, GraduationCap, LockKeyhole, RefreshCw } from 'lucide-react';
import SEO from '../components/SEO';
import { getSupabase } from '../lib/supabaseClient';
import { listCourseLessons, listLearningCourses, listMyLearningProgress, saveLessonProgress, type LearningCourse, type LearningLesson, type LessonProgress } from '../lib/learningService';

export default function Learn() {
  const [courses, setCourses] = useState<LearningCourse[]>([]);
  const [lessons, setLessons] = useState<LearningLesson[]>([]);
  const [progress, setProgress] = useState<LessonProgress[]>([]);
  const [activeCourse, setActiveCourse] = useState<string>('');
  const [loading, setLoading] = useState(true);
  const [message, setMessage] = useState('');
  const [signedIn, setSignedIn] = useState(false);

  async function load() {
    setLoading(true); setMessage('');
    const client = getSupabase();
    if (client) {
      const { data: { user } } = await client.auth.getUser();
      setSignedIn(Boolean(user));
    } else setSignedIn(false);
    const courseResult = await listLearningCourses();
    setCourses(courseResult.data);
    if (courseResult.error) setMessage(courseResult.error);
    const selected = activeCourse && courseResult.data.some(c => c.id === activeCourse)
      ? activeCourse : courseResult.data[0]?.id || '';
    setActiveCourse(selected);
    if (selected) {
      const [lessonResult, progressResult] = await Promise.all([
        listCourseLessons(selected), listMyLearningProgress()
      ]);
      setLessons(lessonResult.data);
      setProgress(progressResult.data);
      if (lessonResult.error || progressResult.error) setMessage(lessonResult.error || progressResult.error || '');
    } else { setLessons([]); setProgress([]); }
    setLoading(false);
  }

  useEffect(() => { void load(); }, []);
  useEffect(() => {
    if (!activeCourse) return;
    let cancelled = false;
    Promise.all([listCourseLessons(activeCourse), listMyLearningProgress()]).then(([l,p]) => {
      if (!cancelled) { setLessons(l.data); setProgress(p.data); }
    });
    return () => { cancelled = true; };
  }, [activeCourse]);

  const completed = useMemo(() => new Set(progress.filter(p => p.status === 'completed').map(p => p.lesson_id)), [progress]);
  const active = courses.find(c => c.id === activeCourse);
  const percent = lessons.length ? Math.round(lessons.filter(l => completed.has(l.id)).length / lessons.length * 100) : 0;

  async function markStarted(lessonId: string) {
    if (!signedIn) { setMessage('You can read lessons without an account. Sign in only when you want to save progress.'); return; }
    const result = await saveLessonProgress(lessonId, 'in_progress');
    if (result.error) setMessage(result.error);
    else { setMessage('Progress saved. Keep learning!'); await load(); }
  }

  return <main className="min-h-screen bg-heritage-cream pt-28 pb-20 px-4">
    <SEO title="Learn Lukenye | Bakenye" description="Structured Lukenye learning courses and lessons." />
    <div className="max-w-6xl mx-auto">
      <header className="rounded-3xl bg-stone-950 text-white p-8 md:p-12 mb-8">
        <div className="flex items-center gap-3 text-amber-300 text-xs font-bold uppercase tracking-[.2em] mb-4"><GraduationCap size={18}/> Bakenye learning centre</div>
        <h1 className="text-4xl md:text-5xl font-serif font-bold mb-4">Learn Lukenye, step by step.</h1>
        <p className="text-stone-300 max-w-2xl">Explore lessons at your own pace. Reading is open to everyone; an account is only needed to save your progress.</p>
      </header>
      {message && <div role="status" className="mb-6 rounded-xl border border-amber-500/30 bg-amber-50 p-4 text-sm text-stone-800">{message}</div>}
      <div className="flex flex-wrap items-center justify-between gap-3 mb-5">
        <h2 className="text-2xl font-serif font-bold text-heritage-brown">Learning paths</h2>
        <button onClick={() => void load()} className="inline-flex items-center gap-2 text-sm font-semibold text-heritage-brown hover:text-heritage-terracotta"><RefreshCw size={16}/> Refresh</button>
      </div>
      {loading ? <p className="py-12 text-center text-stone-500">Loading published courses…</p> : courses.length === 0 ?
        <section className="rounded-2xl border border-dashed border-stone-300 bg-white p-8 text-center">
          <BookOpen className="mx-auto mb-3 text-heritage-terracotta" size={32}/>
          <h3 className="font-bold text-lg mb-2">Courses are being prepared</h3>
          <p className="text-sm text-stone-600 max-w-xl mx-auto">No courses have been published yet. The learning system is ready for verified lessons from Bakenye language contributors. We will not fill it with invented vocabulary.</p>
        </section> :
        <div className="grid md:grid-cols-[280px_1fr] gap-6">
          <aside className="space-y-3">{courses.map(course => <button key={course.id} onClick={() => setActiveCourse(course.id)} className={`w-full text-left rounded-2xl border p-4 transition ${activeCourse === course.id ? 'border-heritage-terracotta bg-amber-50' : 'border-stone-200 bg-white hover:border-stone-400'}`}>
            <span className="text-[10px] uppercase tracking-widest text-stone-500">{course.level}</span><span className="block font-bold mt-1">{course.title}</span><span className="block text-xs text-stone-500 mt-2">{course.description}</span>
          </button>)}</aside>
          <section className="rounded-2xl border border-stone-200 bg-white p-5 md:p-7">
            <div className="flex justify-between gap-4 items-start"><div><h3 className="text-2xl font-serif font-bold">{active?.title}</h3><p className="text-sm text-stone-600 mt-1">{active?.description}</p></div><span className="text-sm font-bold text-heritage-terracotta">{percent}%</span></div>
            <div className="h-2 rounded-full bg-stone-100 my-5 overflow-hidden"><div className="h-full bg-heritage-terracotta" style={{width:`${percent}%`}}/></div>
            <div className="space-y-3">{lessons.map((lesson,index) => <article key={lesson.id} className="border border-stone-100 rounded-xl p-4 flex flex-col sm:flex-row sm:items-center gap-3">
              <div className="w-9 h-9 shrink-0 rounded-full bg-amber-50 text-heritage-terracotta flex items-center justify-center font-bold">{completed.has(lesson.id) ? <CheckCircle2 size={18}/> : index+1}</div>
              <div className="flex-1 min-w-0"><h4 className="font-bold">{lesson.title}</h4><p className="text-sm text-stone-600">{lesson.summary}</p><span className="text-xs text-stone-400 inline-flex items-center gap-1 mt-1"><Clock3 size={12}/>{lesson.estimated_minutes} min</span></div>
              <div className="flex gap-2"><Link to={`/learn/lessons/${lesson.id}`} className="rounded-lg bg-stone-900 text-white px-4 py-2 text-sm font-semibold">Open lesson</Link>{!completed.has(lesson.id) && <button onClick={() => void markStarted(lesson.id)} title="Save progress" className="rounded-lg border px-3 py-2"><LockKeyhole size={16}/></button>}</div>
            </article>)}</div>
            {!signedIn && <p className="text-xs text-stone-500 mt-5">Guest mode: all published lessons are readable. <Link className="underline" to="/login">Sign in</Link> to save progress.</p>}
          </section>
        </div>}
    </div>
  </main>;
}
