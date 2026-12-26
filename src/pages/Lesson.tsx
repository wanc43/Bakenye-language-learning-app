import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { ArrowLeft, CheckCircle2, LockKeyhole } from 'lucide-react';
import SEO from '../components/SEO';
import { getSupabase } from '../lib/supabaseClient';
import { listLessonExercises, saveLessonProgress, type LearningExercise } from '../lib/learningService';

type LessonRecord = { id: string; title: string; body: string; summary: string; estimated_minutes: number; course_id: string };
export default function Lesson() {
  const { id = '' } = useParams();
  const [lesson,setLesson] = useState<LessonRecord|null>(null);
  const [exercises,setExercises] = useState<LearningExercise[]>([]);
  const [answers,setAnswers] = useState<Record<string,string>>({});
  const [revealed,setRevealed] = useState<Record<string,boolean>>({});
  const [message,setMessage] = useState('');
  const [signedIn,setSignedIn] = useState(false);
  const [loading,setLoading] = useState(true);
  useEffect(() => {
    let cancelled=false;
    async function load() {
      const client=getSupabase();
      if(client){const {data:{user}}=await client.auth.getUser();if(!cancelled)setSignedIn(Boolean(user));}
      if(!client){setLoading(false);return;}
      const {data,error}=await client.from('learning_lessons').select('id,title,body,summary,estimated_minutes,course_id').eq('id',id).eq('is_published',true).maybeSingle();
      if(cancelled)return;
      if(error || !data){setMessage(error?.message || 'Lesson not found or not published.');setLoading(false);return;}
      setLesson(data as LessonRecord);
      const ex=await listLessonExercises(id);
      if(!cancelled){setExercises(ex.data);if(ex.error)setMessage(ex.error);setLoading(false);}
    }
    void load();return()=>{cancelled=true;};
  },[id]);
  async function finish() {
    if(!signedIn){setMessage('You can finish reading as a guest. Sign in to save your completion.');return;}
    const result=await saveLessonProgress(id,'completed');
    setMessage(result.error || 'Lesson completed. Your progress is saved.');
  }
  return <main className="min-h-screen bg-heritage-cream pt-28 pb-20 px-4"><SEO title={lesson?.title || 'Lesson | Bakenye'} description={lesson?.summary || 'Lukenye lesson'}/><article className="max-w-3xl mx-auto">
    <Link to="/learn" className="inline-flex gap-2 items-center text-sm font-semibold text-heritage-brown mb-6"><ArrowLeft size={16}/> All learning paths</Link>
    {loading?<p className="py-20 text-center">Loading lesson…</p>:!lesson?<div className="rounded-2xl bg-white p-8">{message || 'Lesson unavailable.'}</div>:<>
      <header className="rounded-3xl bg-stone-950 text-white p-8 mb-7"><p className="text-xs uppercase tracking-widest text-amber-300 mb-3">Lukenye lesson · {lesson.estimated_minutes} min</p><h1 className="text-3xl md:text-4xl font-serif font-bold">{lesson.title}</h1><p className="text-stone-300 mt-3">{lesson.summary}</p></header>
      <div className="rounded-2xl bg-white border border-stone-200 p-6 md:p-9 prose max-w-none whitespace-pre-wrap leading-8">{lesson.body}</div>
      {exercises.length>0 && <section className="mt-7 rounded-2xl bg-white border p-6">
        <h2 className="text-xl font-bold mb-2">Practice</h2>
        <p className="text-sm text-stone-500 mb-5">Try each activity, then reveal the guidance. These activities are not automatically graded yet.</p>
        {exercises.map((ex,i)=><div key={ex.id} className="mb-6 border-b border-stone-100 pb-5 last:border-0">
          <p className="font-semibold mb-3">{i+1}. {ex.prompt}</p>
          {ex.exercise_type==='multiple_choice' ? (ex.options||[]).map(option=><label key={option} className="flex gap-2 items-center py-2 text-sm"><input type="radio" name={ex.id} value={option} checked={answers[ex.id]===option} onChange={()=>setAnswers(a=>({...a,[ex.id]:option}))}/>{option}</label>) : <textarea className="w-full rounded-lg border p-3 text-sm" rows={3} value={answers[ex.id]||''} onChange={e=>setAnswers(a=>({...a,[ex.id]:e.target.value}))} placeholder="Write your answer"/>}
          {ex.explanation && <div className="mt-3">
            <button type="button" onClick={()=>setRevealed(v=>({...v,[ex.id]:!v[ex.id]}))} className="text-sm font-semibold text-heritage-terracotta">{revealed[ex.id]?'Hide guidance':'Show guidance'}</button>
            {revealed[ex.id] && <p className="mt-2 rounded-lg bg-amber-50 p-3 text-sm leading-6">{ex.explanation}</p>}
          </div>}
        </div>)}
      </section>}
      <div className="mt-7 flex flex-wrap gap-3 items-center"><button onClick={()=>void finish()} className="inline-flex gap-2 items-center rounded-xl bg-heritage-terracotta text-white px-5 py-3 font-bold"><CheckCircle2 size={18}/> Mark complete</button>{!signedIn&&<span className="text-xs text-stone-500 inline-flex gap-1 items-center"><LockKeyhole size={13}/> Sign in to save progress</span>}</div>
    </>}
    {message&&<p role="status" className="mt-4 rounded-xl bg-amber-50 p-4 text-sm">{message}</p>}
  </article></main>;
}
