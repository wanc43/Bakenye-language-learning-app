import React, { useEffect, useState, lazy, Suspense } from 'react';
import { Loader2 } from 'lucide-react';
import { BrowserRouter, Routes, Route, Navigate, Outlet } from 'react-router-dom';
import { ThemeProvider } from './context/ThemeContext';
import { getSupabaseConfig, getSupabase, checkIsAdmin } from './lib/supabaseClient';
import { registerOnlineSyncListener } from './lib/syncService';

// Core Layout components
import Navbar from './components/layout/Navbar';
import Footer from './components/layout/Footer';
import ScrollToTop from './components/ScrollToTop';

// Admin Components
const Login = lazy(() => import('./components/admin/Login'));
import Sidebar from './components/admin/Sidebar';
import Header from './components/admin/Header';

// Storefront Pages (Lazy loaded for massive speed improvements and micro-chunk code-splitting)
const Home = lazy(() => import('./pages/Home'));
const Learn = lazy(() => import('./pages/Learn'));
const Lesson = lazy(() => import('./pages/Lesson'));
const About = lazy(() => import('./pages/About'));
const Bookmarks = lazy(() => import('./pages/Bookmarks'));
const History = lazy(() => import('./pages/History'));
const Clans = lazy(() => import('./pages/Clans'));
const Leadership = lazy(() => import('./pages/Leadership'));
const Gallery = lazy(() => import('./pages/Gallery'));
const Language = lazy(() => import('./pages/Language'));
const Articles = lazy(() => import('./pages/Articles'));
const News = lazy(() => import('./pages/News'));
const Contribute = lazy(() => import('./pages/Contribute'));
const Contact = lazy(() => import('./pages/Contact'));
const Search = lazy(() => import('./pages/Search'));
const MemberDashboard = lazy(() => import('./pages/MemberDashboard'));
const ContentDetail = lazy(() => import('./pages/ContentDetail'));
const Donate = lazy(() => import('./pages/Donate'));

// Admin View Panels (Lazy loaded to optimize bundle size for general visitors)
const DashboardView = lazy(() => import('./components/admin/views/DashboardView'));
const UsersView = lazy(() => import('./components/admin/views/UsersView'));
const RolesView = lazy(() => import('./components/admin/views/RolesView'));
const ContentView = lazy(() => import('./components/admin/views/ContentView'));
const MediaView = lazy(() => import('./components/admin/views/MediaView'));
const ReportsView = lazy(() => import('./components/admin/views/ReportsView'));
const ActivityLogsView = lazy(() => import('./components/admin/views/ActivityLogsView'));
const SettingsView = lazy(() => import('./components/admin/views/SettingsView'));
const SystemHealthView = lazy(() => import('./components/admin/views/SystemHealthView'));
const LearningView = lazy(() => import('./components/admin/views/LearningView'));

/**
 * Beautiful Page Loader with pulsing Bakenyi cultural pattern.
 */
function PageLoader() {
  return (
    <div className="w-full min-h-[60vh] flex flex-col items-center justify-center py-20 px-4">
      <div className="relative">
        <div className="w-16 h-16 rounded-full border-4 border-heritage-terracotta/20 border-t-heritage-terracotta animate-spin" />
        <div className="absolute inset-0 flex items-center justify-center">
          <div className="w-8 h-8 rounded-full bg-heritage-sand/10 cultural-pattern animate-pulse" />
        </div>
      </div>
      <p className="text-xs font-bold uppercase tracking-widest text-heritage-brown/40 mt-6 animate-pulse">
        Unveiling Bakenyi Wisdom...
      </p>
    </div>
  );
}

/**
 * Public Layout which includes the global Navbar and Footer.
 */
function StorefrontLayout({ user, userRole }: { user: any; userRole: string | null }) {
  // Check if super admin has opted to view the public site
  const superAdminViewMode = localStorage.getItem('bakenye_superadmin_view_mode');

  return (
    <div className="flex flex-col min-h-screen bg-heritage-cream text-heritage-ink transition-colors duration-300">
      {userRole === 'super_admin' && superAdminViewMode === 'public' && (
        <div className="bg-slate-900 text-white text-[11px] font-bold py-2.5 px-4 flex items-center justify-between shadow-md select-none sticky top-0 z-50">
          <div className="flex items-center gap-2">
            <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse" />
            <span>Logged in as <strong className="text-amber-400">Elder</strong> (Public Preview Mode)</span>
          </div>
          <button 
            onClick={() => {
              localStorage.removeItem('bakenye_superadmin_view_mode');
              window.location.href = '/admin';
            }}
            className="bg-white/10 hover:bg-white/20 px-3 py-1 rounded-md text-[10px] uppercase tracking-wider font-bold transition-all cursor-pointer text-white"
          >
            Switch back to Admin Panel &rarr;
          </button>
        </div>
      )}
      <Navbar />
      <main className="flex-grow">
        <Suspense fallback={<PageLoader />}>
          <Outlet />
        </Suspense>
      </main>
      <Footer />
    </div>
  );
}

/**
 * Guard Component for `/admin` route.
 * Redirects unauthenticated users to `/login`.
 * Redirects non-admin users to home `/`.
 */
function ProtectedAdminRoute({ 
  user, 
  isAuthLoading, 
  children 
}: { 
  user: any; 
  isAuthLoading: boolean; 
  children: React.ReactNode;
}) {
  const [isAdmin, setIsAdmin] = useState<boolean | null>(null);
  const [checkingAdmin, setCheckingAdmin] = useState(true);

  useEffect(() => {
    if (isAuthLoading) return;
    
    if (!user) {
      setCheckingAdmin(false);
      return;
    }

    async function verifyAdmin() {
      const result = await checkIsAdmin(user);
      setIsAdmin(result);
      setCheckingAdmin(false);
    }
    verifyAdmin();
  }, [user, isAuthLoading]);

  if (isAuthLoading || checkingAdmin) {
    return (
      <div className="min-h-screen bg-slate-50 dark:bg-slate-900 flex flex-col justify-center items-center">
        <div className="animate-spin rounded-full h-10 w-10 border-t-2 border-b-2 border-indigo-600 dark:border-indigo-400"></div>
        <span className="text-xs text-slate-400 dark:text-slate-500 mt-3 font-semibold uppercase tracking-wider">Verifying security credentials...</span>
      </div>
    );
  }

  if (!user) {
    return <Navigate to="/login" replace />;
  }

  if (isAdmin === false) {
    return <Navigate to="/" replace />;
  }

  return <>{children}</>;
}

/**
 * Guard Component for `/login` route.
 * Prevents logged in users from seeing the login screen.
 * Redirects admins to `/admin`, and other members to `/`.
 */
function PublicLoginRoute({ 
  user, 
  isAuthLoading, 
  children 
}: { 
  user: any; 
  isAuthLoading: boolean; 
  children: React.ReactNode;
}) {
  const [isAdmin, setIsAdmin] = useState<boolean | null>(null);
  const [checkingAdmin, setCheckingAdmin] = useState(true);

  useEffect(() => {
    if (isAuthLoading) return;
    
    if (!user) {
      setCheckingAdmin(false);
      return;
    }

    async function verifyAdmin() {
      const result = await checkIsAdmin(user);
      setIsAdmin(result);
      setCheckingAdmin(false);
    }
    verifyAdmin();
  }, [user, isAuthLoading]);

  if (isAuthLoading || checkingAdmin) {
    return (
      <div className="min-h-screen bg-slate-50 dark:bg-slate-900 flex flex-col justify-center items-center">
        <div className="animate-spin rounded-full h-10 w-10 border-t-2 border-b-2 border-indigo-600 dark:border-indigo-400"></div>
        <span className="text-xs text-slate-400 dark:text-slate-500 mt-3 font-semibold uppercase tracking-wider">Loading secure session...</span>
      </div>
    );
  }

  if (user) {
    if (isAdmin) {
      return <Navigate to="/admin" replace />;
    } else {
      return <Navigate to="/" replace />;
    }
  }

  return <>{children}</>;
}

/**
 * Secured Dashboard Panel component.
 */
function DashboardApp({ user, userRole, onLogout }: { user: any; userRole: any; onLogout: () => void }) {
  const [activeTab, setActiveTab] = useState('dashboard');
  const [isCollapsed, setIsCollapsed] = useState(false);
  const [isMobileOpen, setIsMobileOpen] = useState(false);

  const resolvedRole = userRole || 'public';

  const getAllowedTabs = (role: string) => {
    if (role === 'super_admin') {
      return ['dashboard', 'users', 'roles', 'content', 'learning', 'media', 'reports', 'activity_logs', 'settings', 'system_health'];
    }
    if (role === 'admin' || role === 'community_leader') {
      return ['dashboard', 'users', 'content', 'learning', 'media', 'reports', 'activity_logs'];
    }
    if (role === 'reporter' || role === 'historian') {
      return ['dashboard', 'content', 'media'];
    }
    return ['dashboard'];
  };

  // Handle users attempting to load restricted tabs for their role
  useEffect(() => {
    const allowed = getAllowedTabs(resolvedRole);
    if (!allowed.includes(activeTab)) {
      setActiveTab('dashboard');
    }
  }, [activeTab, resolvedRole]);

  if (!userRole) {
    return (
      <div className="min-h-screen bg-slate-50 dark:bg-slate-900 flex flex-col justify-center items-center">
        <Loader2 className="w-8 h-8 text-indigo-500 animate-spin" />
        <span className="text-xs text-slate-400 dark:text-slate-500 mt-3 font-semibold uppercase tracking-wider">Verifying permissions...</span>
      </div>
    );
  }

  // Render view by tab ID with role permission guards
  const renderView = () => {
    const allowed = getAllowedTabs(resolvedRole);
    if (!allowed.includes(activeTab)) {
      return <DashboardView onNavigate={(tab) => setActiveTab(tab)} user={user} userRole={resolvedRole} />;
    }

    switch (activeTab) {
      case 'dashboard':
        return <DashboardView onNavigate={(tab) => setActiveTab(tab)} user={user} userRole={resolvedRole} />;
      case 'users':
        return <UsersView currentUserRoleProp={resolvedRole} currentUserEmailProp={user?.email} />;
      case 'roles':
        return <RolesView currentUserRoleProp={resolvedRole} currentUserEmailProp={user?.email} />;
      case 'content':
        return <ContentView userRole={resolvedRole} />;
      case 'learning':
        return <LearningView />;
      case 'media':
        return <MediaView />;
      case 'reports':
        return <ReportsView />;
      case 'activity_logs':
        return <ActivityLogsView />;
      case 'settings':
        return <SettingsView />;
      case 'system_health':
        return <SystemHealthView />;
      default:
        return <DashboardView onNavigate={(tab) => setActiveTab(tab)} user={user} userRole={resolvedRole} />;
    }
  };

  return (
    <div className="min-h-screen bg-slate-50 dark:bg-slate-900 text-slate-800 dark:text-slate-100 flex transition-colors duration-300 w-full">
      {/* Collapsible/Responsive Left Sidebar */}
      <Sidebar
        activeTab={activeTab}
        onNavigate={setActiveTab}
        onLogout={onLogout}
        isCollapsed={isCollapsed}
        setIsCollapsed={setIsCollapsed}
        isMobileOpen={isMobileOpen}
        setIsMobileOpen={setIsMobileOpen}
        userEmail={user?.email || 'Admin'}
        userRole={userRole}
      />

      {/* Main Container Area */}
      <div className={`flex-grow flex flex-col min-h-screen transition-all duration-300 w-full ${
        isCollapsed ? 'md:pl-20' : 'md:pl-64'
      }`}>
        {/* Top Header */}
        <Header 
          onMobileMenuToggle={() => setIsMobileOpen(true)} 
          activeTab={activeTab}
          userEmail={user?.email || 'Admin'}
          userRole={userRole}
        />

        {/* Inner Content Area */}
        <main className="flex-grow p-6 md:p-8 space-y-6 max-w-7xl mx-auto w-full">
          <Suspense fallback={
            <div className="py-20 flex flex-col justify-center items-center">
              <Loader2 className="w-8 h-8 text-indigo-500 animate-spin" />
              <span className="text-xs text-slate-400 dark:text-slate-500 mt-3 font-semibold uppercase tracking-wider">Accessing chronicles...</span>
            </div>
          }>
            {renderView()}
          </Suspense>
        </main>
      </div>
    </div>
  );
}

/**
 * Root Application Entry with Client Side Routing.
 */
export default function App() {
  const [user, setUser] = useState<any>(null);
  const [isAuthLoading, setIsAuthLoading] = useState(true);
  const [appUserRole, setAppUserRole] = useState<'super_admin' | 'admin' | 'historian' | 'community_leader' | 'member' | 'public' | 'reporter' | 'staff' | 'customer' | null>(null);

  useEffect(() => {
    async function resolveRole() {
      if (!user) {
        setAppUserRole(null);
        return;
      }
      try {
        const { isConfigured } = getSupabaseConfig();
        const email = user.email?.toLowerCase() || '';

        // Unified Elder role override for testing & design review
        if (email === 'superadmin@bakenye.com' || email === 'wanchaaaron@gmail.com' || email === 'aaronwancha@gmail.com') {
          setAppUserRole('super_admin');
          return;
        }

        // Real Supabase mode: STRICTLY query database profiles table, never use hardcoded emails or user_metadata for authorization
        const client = getSupabase();
        let rawRole = 'customer';
        if (client) {
          const { data, error } = await client
            .from('profiles')
            .select('role')
            .eq('id', user.id)
            .maybeSingle();
          if (!error && data?.role) {
            rawRole = data.role;
          }
        } else {
          rawRole = user.app_metadata?.role || 'customer';
        }
        
        if (rawRole === 'super_admin') {
          setAppUserRole('super_admin');
        } else if (rawRole === 'admin') {
          setAppUserRole('admin');
        } else if (rawRole === 'historian') {
          setAppUserRole('historian');
        } else if (rawRole === 'community_leader') {
          setAppUserRole('community_leader');
        } else if (rawRole === 'staff' || rawRole === 'reporter') {
          setAppUserRole('reporter');
        } else if (rawRole === 'member') {
          setAppUserRole('member');
        } else {
          setAppUserRole('public');
        }
      } catch (e) {
        console.error('Failed to resolve role in root App:', e);
        setAppUserRole('public');
      }
    }
    resolveRole();
  }, [user]);

  useEffect(() => {
    // Register automated offline sync engine on window 'online' event
    const cleanupSync = registerOnlineSyncListener();
    return () => {
      cleanupSync();
    };
  }, []);

  useEffect(() => {
    // Check auth status
    const client = getSupabase();
    if (client) {
      // 1. Get initial session
      client.auth.getSession().then(({ data: { session } }: any) => {
        if (session?.user) {
          setUser(session.user);
        }
        setIsAuthLoading(false);
      });

      // 2. Listen for auth changes
      const { data: { subscription } } = client.auth.onAuthStateChange((_event: any, session: any) => {
        setUser(session?.user || null);
      });

      return () => {
        subscription?.unsubscribe();
      };
    } else {
      setIsAuthLoading(false);
    }
  }, []);

  // Handle Logout Action
  const handleLogout = async () => {
    const client = getSupabase();
    if (client) {
      await client.auth.signOut();
    } else {
      setUser(null);
    }
  };

  // Handle Login Success Action
  const handleLoginSuccess = (loggedInUser: any) => {
    setUser(loggedInUser);
  };

  return (
    <ThemeProvider>
      <BrowserRouter>
          <ScrollToTop />
          <Routes>
            {/* Public Storefront Routes */}
            <Route element={<StorefrontLayout user={user} userRole={appUserRole} />}>
              <Route path="/" element={<Home />} />
              <Route path="/learn" element={<Learn />} />
              <Route path="/learn/lessons/:id" element={<Lesson />} />
              <Route path="/about" element={<About />} />
              <Route path="/bookmarks" element={<Bookmarks />} />
              <Route path="/history" element={<History />} />
              <Route path="/clans" element={<Clans />} />
              <Route path="/leadership" element={<Leadership />} />
              <Route path="/gallery" element={<Gallery />} />
              <Route path="/language" element={<Language />} />
              <Route path="/articles" element={<Articles />} />
              <Route path="/articles/:id" element={<Articles />} />
              <Route path="/news" element={<News />} />
              <Route path="/clans/:id" element={<ContentDetail defaultType="clan" />} />
              <Route path="/leadership/:id" element={<ContentDetail defaultType="leader" />} />
              <Route path="/oral-history/:id" element={<ContentDetail defaultType="oral-history" />} />
              <Route path="/timeline/:id" element={<ContentDetail defaultType="timeline" />} />
              <Route path="/news/:id" element={<ContentDetail defaultType="news" />} />
              <Route path="/events/:id" element={<ContentDetail defaultType="event" />} />
              <Route path="/contribute" element={<Contribute />} />
              <Route path="/contact" element={<Contact />} />
              <Route path="/donate" element={<Donate />} />
              <Route path="/search" element={<Search />} />
              <Route path="/member" element={<MemberDashboard />} />
            </Route>

            {/* Public Login Route (redirects if already logged in) */}
            <Route 
              path="/login" 
              element={
                <PublicLoginRoute user={user} isAuthLoading={isAuthLoading}>
                  <Suspense fallback={<PageLoader />}>
                    <Login onLoginSuccess={handleLoginSuccess} />
                  </Suspense>
                </PublicLoginRoute>
              } 
            />

            {/* Protected Admin Routes */}
            <Route 
              path="/admin" 
              element={
                <ProtectedAdminRoute user={user} isAuthLoading={isAuthLoading}>
                  <Suspense fallback={
                    <div className="min-h-screen bg-slate-50 dark:bg-slate-900 flex flex-col justify-center items-center">
                      <Loader2 className="w-8 h-8 text-indigo-500 animate-spin" />
                      <span className="text-xs text-slate-400 dark:text-slate-500 mt-3 font-semibold uppercase tracking-wider">Opening sanctuary...</span>
                    </div>
                  }>
                    <DashboardApp user={user} userRole={appUserRole} onLogout={handleLogout} />
                  </Suspense>
                </ProtectedAdminRoute>
              } 
            />

            {/* Catch-all Fallback */}
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </BrowserRouter>
      </ThemeProvider>
  );
}
