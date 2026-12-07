import { create } from 'zustand';
import { supabase } from '../services/supabaseClient';
import { getLocaleText } from '../i18n/languageStore';

export const useAuthStore = create((set, get) => {
  let authRunId = 0;
  let adminCheckId = 0;
  let authSubscription = null;
  const pendingAdminChecks = new Set();

  const consumePendingRedirect = () => {
    const pendingRedirect = sessionStorage.getItem('auth_redirect_target');
    if (!pendingRedirect) return;

    sessionStorage.removeItem('auth_redirect_target');
    const nextUrl = pendingRedirect.startsWith('http') ? pendingRedirect : `${window.location.origin}${pendingRedirect}`;
    window.history.pushState({}, '', nextUrl);
    window.dispatchEvent(new PopStateEvent('popstate'));
  };

  return {
  user: null,
  userName: null,
  isAdmin: false,
  loading: true,

  initAuth: () => {
    authSubscription?.unsubscribe();
    pendingAdminChecks.forEach((timer) => clearTimeout(timer));
    pendingAdminChecks.clear();

    const runId = ++authRunId;
    set({ loading: true });

    const { data: { subscription } } = supabase.auth.onAuthStateChange((event, session) => {
      if (runId !== authRunId) return;

      const user = session?.user ?? null;
      const previousUser = get().user;
      const isSameUser = user?.id === previousUser?.id;
      const checkId = ++adminCheckId;
      const name = !user || user.is_anonymous
        ? null
        : user.user_metadata?.full_name || getLocaleText('loggedInUser');

      set({
        user,
        userName: name,
        isAdmin: user && isSameUser ? get().isAdmin : false,
        ...(event === 'INITIAL_SESSION' || !user ? { loading: event === 'INITIAL_SESSION' } : {}),
      });

      if (!user) {
        if (event === 'INITIAL_SESSION') set({ loading: false });
        return;
      }

      consumePendingRedirect();

      const timer = setTimeout(async () => {
        pendingAdminChecks.delete(timer);
        if (runId !== authRunId || checkId !== adminCheckId) return;

        try {
          const { data: isAdmin, error } = await supabase.rpc('is_admin');
          if (error) throw error;
          if (runId === authRunId && checkId === adminCheckId) {
            set({ isAdmin: Boolean(isAdmin), loading: false });
          }
        } catch (error) {
          if (runId !== authRunId || checkId !== adminCheckId) return;
          console.error('Failed to check Supabase admin status:', error);
          set({ isAdmin: false, loading: false });
        }
      }, 0);

      pendingAdminChecks.add(timer);
    });

    authSubscription = subscription;

    return () => {
      if (runId !== authRunId) return;
      authRunId += 1;
      adminCheckId += 1;
      authSubscription?.unsubscribe();
      authSubscription = null;
      pendingAdminChecks.forEach((timer) => clearTimeout(timer));
      pendingAdminChecks.clear();
    };
  },

  ensurePublisherSession: async () => {
    const { data: { session }, error: sessionError } = await supabase.auth.getSession();
    if (sessionError) throw sessionError;
    if (session?.user) return session;

    const { data, error } = await supabase.auth.signInAnonymously();
    if (error) throw error;
    if (!data.session) throw new Error(getLocaleText('publisherSessionUnavailable'));
    return data.session;
  },

  // 保持目前頁面不變，登入完成後回到現在所在頁面
  loginWithGoogle: async () => {
    const currentPagePath = `${window.location.pathname}${window.location.search}${window.location.hash}`;
    sessionStorage.setItem('auth_redirect_target', currentPagePath || '/home');

    await supabase.auth.signInWithOAuth({
      provider: 'google',
      options: {
        redirectTo: window.location.origin,
        queryParams: {
          prompt: 'select_account',
          access_type: 'offline'
        }
      }
    });
  },

  logout: async () => {
    await supabase.auth.signOut();
    set({ user: null, userName: null, isAdmin: false });
  }
  };
});
