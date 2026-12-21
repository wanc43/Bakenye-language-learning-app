import { useEffect, useState, type FormEvent } from 'react';
import { BookOpen, Plus, RefreshCw, Save } from 'lucide-react';
import { getSupabase } from '../../../lib/supabaseClient';

type Course = { id:string; title:string; slug:string; description:string; level:string; is_published:boolean };
type Lesson = { id:string; title:string; slug:string; summary:string; body:string; is_published:boolean };

const emptyCourse = { title:'', slug:'', description:'', level:'beginner', is_published:false };
const emptyLesson = { title:'', slug:'', summary:'', body:'', is_published:false };

export default function LearningView() {
  const [courses,setCourses]=useState<Course[]>([]);
  const [lessons,setLessons]=useState<Lesson[]>([]);
  const [courseForm,setCourseForm]=useState(emptyCourse);
  const [lessonForm,setLessonForm]=useState(emptyLesson);
  const [selectedCourse,setSelectedCourse]=useState('');
  const [busy,setBusy]=useState(false);
  const [message,setMessage]=useState('');

  async function load() {
    const client=getSupabase();
    if(!client){setMessage('Connect Supabase before creating courses.');return;}
    setBusy(true);
    const {data,error}=await client.from('learning_courses').select('id,title,slug,description,level,is_published').order('sort_order');
    if(error)setMessage(error.message);
    else {
      const list=(data||[]) as Course[];setCourses(list);
      const selected=selectedCourse && list.some(c=>c.id===selectedCourse)?selectedCourse:list[0]?.id||'';
      setSelectedCourse(selected);
      if(selected){const result=await client.from('learning_lessons').select('id,title,slug,summary,body,is_published').eq('course_id',selected).order('sort_order');if(result.error)setMessage(result.error.message);else setLessons((result.data||[]) as Lesson[]);}
      else setLessons([]);
    }
    setBusy(false);
  }
  useEffect(()=>{void load();},[]);

  async function createCourse(e:FormEvent) {
    e.preventDefault();const client=getSupabase();if(!client)return;
    setBusy(true);setMessage('');
    const slug=courseForm.slug.trim().toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'');
    const {error}=await client.from('learning_courses').insert({...courseForm,slug});
    setBusy(false);if(error)setMessage(error.message);else{setCourseForm(emptyCourse);setMessage('Course saved.');await load();}
  }
  async function createLesson(e:FormEvent) {
    e.preventDefault();const client=getSupabase();if(!client||!selectedCourse)return;
    setBusy(true);setMessage('');
    const slug=lessonForm.slug.trim().toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'');
    const {error}=await client.from('learning_lessons').insert({...lessonForm,slug,course_id:selectedCourse,estimated_minutes:5});
    setBusy(false);if(error)setMessage(error.message);else{setLessonForm(emptyLesson);setMessage('Lesson saved.');await load();}
  }

  const field='w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 text-sm text-slate-900';
  return <section className="space-y-6">
    <header className="flex flex-wrap items-center justify-between gap-3"><div><h1 className="text-2xl font-bold">Learning content</h1><p className="text-sm text-slate-500 mt-1">Create courses and lessons. Only publish content checked by a Lukenye language authority.</p></div><button onClick={()=>void load()} className="inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm"><RefreshCw size={15}/> Refresh</button></header>
    {message&&<p role="status" className="rounded-lg bg-amber-50 border border-amber-200 p-3 text-sm text-amber-950">{message}</p>}
    <div className="grid lg:grid-cols-2 gap-6">
      <form onSubmit={createCourse} className="rounded-xl border bg-white p-5 space-y-3">
        <h2 className="font-bold flex items-center gap-2"><BookOpen size={18}/> New course</h2>
        <input className={field} placeholder="Course title" required value={courseForm.title} onChange={e=>setCourseForm(v=>({...v,title:e.target.value}))}/>
        <input className={field} placeholder="URL slug (e.g. greetings)" required value={courseForm.slug} onChange={e=>setCourseForm(v=>({...v,slug:e.target.value}))}/>
        <textarea className={field} placeholder="Short description" rows={3} value={courseForm.description} onChange={e=>setCourseForm(v=>({...v,description:e.target.value}))}/>
        <select className={field} value={courseForm.level} onChange={e=>setCourseForm(v=>({...v,level:e.target.value}))}><option value="beginner">Beginner</option><option value="intermediate">Intermediate</option><option value="advanced">Advanced</option></select>
        <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={courseForm.is_published} onChange={e=>setCourseForm(v=>({...v,is_published:e.target.checked}))}/> Publish course</label>
        <button disabled={busy} className="inline-flex items-center gap-2 rounded-lg bg-indigo-600 px-4 py-2.5 text-white text-sm font-semibold disabled:opacity-50"><Plus size={16}/> Save course</button>
      </form>
      <form onSubmit={createLesson} className="rounded-xl border bg-white p-5 space-y-3">
        <h2 className="font-bold">New lesson</h2>
        <select className={field} value={selectedCourse} onChange={e=>setSelectedCourse(e.target.value)} required><option value="">Choose a course</option>{courses.map(c=><option key={c.id} value={c.id}>{c.title}</option>)}</select>
        <input className={field} placeholder="Lesson title" required value={lessonForm.title} onChange={e=>setLessonForm(v=>({...v,title:e.target.value}))}/>
        <input className={field} placeholder="URL slug" required value={lessonForm.slug} onChange={e=>setLessonForm(v=>({...v,slug:e.target.value}))}/>
        <input className={field} placeholder="Short summary" value={lessonForm.summary} onChange={e=>setLessonForm(v=>({...v,summary:e.target.value}))}/>
        <textarea className={field} placeholder="Verified lesson text. Do not invent translations." rows={7} required value={lessonForm.body} onChange={e=>setLessonForm(v=>({...v,body:e.target.value}))}/>
        <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={lessonForm.is_published} onChange={e=>setLessonForm(v=>({...v,is_published:e.target.checked}))}/> Publish lesson</label>
        <button disabled={busy||!selectedCourse} className="inline-flex items-center gap-2 rounded-lg bg-indigo-600 px-4 py-2.5 text-white text-sm font-semibold disabled:opacity-50"><Save size={16}/> Save lesson</button>
      </form>
    </div>
    <div className="rounded-xl border bg-white p-5"><h2 className="font-bold mb-3">Existing courses</h2>{courses.length===0?<p className="text-sm text-slate-500">No courses yet.</p>:<ul className="divide-y">{courses.map(c=><li key={c.id} className="py-3 flex items-center justify-between gap-3"><div><p className="font-semibold">{c.title}</p><p className="text-xs text-slate-500">{c.level} · {c.slug}</p></div><span className={`text-xs rounded-full px-2 py-1 ${c.is_published?'bg-emerald-50 text-emerald-700':'bg-slate-100 text-slate-600'}`}>{c.is_published?'Published':'Draft'}</span></li>)}</ul>}</div>
    {selectedCourse&&<div className="rounded-xl border bg-white p-5"><h2 className="font-bold mb-3">Lessons in selected course</h2>{lessons.length===0?<p className="text-sm text-slate-500">No lessons yet.</p>:<ul className="divide-y">{lessons.map(l=><li key={l.id} className="py-3 flex justify-between gap-3"><span className="font-medium">{l.title}</span><span className="text-xs text-slate-500">{l.is_published?'Published':'Draft'}</span></li>)}</ul>}</div>}
  </section>;
}
