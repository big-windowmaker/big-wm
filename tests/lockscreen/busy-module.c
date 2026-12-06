/* SPDX-License-Identifier: GPL-2.0-or-later
 * Módulo do GTK (GTK_MODULES) só para o lock-wayland.sh: com SIGUSR2, o
 * campo de senha que tem texto fica insensível, como o window_set_busy do
 * gtklock 5 enquanto o PAM confere a senha (o SIGUSR1 o gtklock usa para
 * sair). Sem o PAM: nada de senha de verdade no teste. */
#include <glib-unix.h>
#include <gtk/gtk.h>
#include <signal.h>

static void
make_busy(GtkWidget *w, gpointer data)
{
	(void)data;
	if (GTK_IS_ENTRY(w) && gtk_entry_get_text_length(GTK_ENTRY(w)) > 0)
		gtk_widget_set_sensitive(w, FALSE);
	else if (GTK_IS_CONTAINER(w))
		gtk_container_forall(GTK_CONTAINER(w), make_busy, NULL);
}

static gboolean
on_usr2(gpointer data)
{
	(void)data;
	GList *tops = gtk_window_list_toplevels();
	for (GList *l = tops; l; l = l->next)
		make_busy(l->data, NULL);
	g_list_free(tops);
	return G_SOURCE_CONTINUE;
}

G_MODULE_EXPORT void gtk_module_init(gint *argc, gchar ***argv);

G_MODULE_EXPORT void
gtk_module_init(gint *argc, gchar ***argv)
{
	(void)argc;
	(void)argv;
	g_unix_signal_add(SIGUSR2, on_usr2, NULL);
}
