use std::collections::HashSet;
use std::io;

use anyhow::Result;
use crossterm::event::{self, Event, KeyCode, KeyEventKind};
use crossterm::execute;
use crossterm::terminal::{
    disable_raw_mode, enable_raw_mode, EnterAlternateScreen, LeaveAlternateScreen,
};
use ratatui::backend::CrosstermBackend;
use ratatui::layout::{Constraint, Direction, Layout};
use ratatui::style::{Color, Modifier, Style};
use ratatui::text::{Line, Span};
use ratatui::widgets::{Block, Borders, List, ListItem, ListState, Paragraph};
use ratatui::Terminal;

use crate::airlock::{format_bytes, AirlockSelection};
use crate::session::storage::DiffEntry;
use crate::session::SessionState;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum ActivePane {
    Files,
    Aliases,
}

pub fn run_tui(session: &SessionState, entries: &[DiffEntry]) -> Result<AirlockSelection> {
    enable_raw_mode()?;
    let mut stdout = io::stdout();
    execute!(stdout, EnterAlternateScreen)?;
    let backend = CrosstermBackend::new(stdout);
    let mut terminal = Terminal::new(backend)?;

    let res = run_event_loop(&mut terminal, session, entries);

    disable_raw_mode()?;
    execute!(terminal.backend_mut(), LeaveAlternateScreen)?;
    terminal.show_cursor()?;

    res
}

fn run_event_loop(
    terminal: &mut Terminal<CrosstermBackend<io::Stdout>>,
    session: &SessionState,
    entries: &[DiffEntry],
) -> Result<AirlockSelection> {
    let mut active_pane = ActivePane::Files;
    let mut show_noise = false;
    let mut kept_files: HashSet<usize> = HashSet::new();
    let mut kept_aliases: HashSet<usize> = HashSet::new();

    let mut file_state = ListState::default();
    file_state.select(Some(0));
    let mut alias_state = ListState::default();
    if !session.aliases.is_empty() {
        alias_state.select(Some(0));
    }

    let total_bytes: u64 = entries.iter().map(|e| e.size_bytes).sum();

    loop {
        let visible_indices: Vec<usize> = entries
            .iter()
            .enumerate()
            .filter(|(_, e)| show_noise || !e.is_noise)
            .map(|(i, _)| i)
            .collect();

        if visible_indices.is_empty() {
            file_state.select(None);
        } else if let Some(sel) = file_state.selected() {
            if sel >= visible_indices.len() {
                file_state.select(Some(visible_indices.len() - 1));
            }
        } else {
            file_state.select(Some(0));
        }

        terminal.draw(|frame| {
            let chunks = Layout::default()
                .direction(Direction::Vertical)
                .constraints([
                    Constraint::Length(3),
                    Constraint::Min(8),
                    Constraint::Length(3),
                ])
                .split(frame.area());

            let header = Paragraph::new(Line::from(vec![
                Span::styled(
                    format!(" BURN-IT AIRLOCK — {} ", session.id),
                    Style::default()
                        .fg(Color::Black)
                        .bg(Color::Yellow)
                        .add_modifier(Modifier::BOLD),
                ),
                Span::raw(format!(
                    "  Burn: {} ({} files) | Keep files: {} | Keep aliases: {}/{}",
                    format_bytes(total_bytes),
                    entries.len(),
                    kept_files.len(),
                    kept_aliases.len(),
                    session.aliases.len()
                )),
            ]))
            .block(Block::default().borders(Borders::ALL).title("Session Summary"));
            frame.render_widget(header, chunks[0]);

            match active_pane {
                ActivePane::Files => {
                    let items: Vec<ListItem> = visible_indices
                        .iter()
                        .map(|&idx| {
                            let e = &entries[idx];
                            let mark = if kept_files.contains(&idx) {
                                "[KEEP]"
                            } else {
                                "[BURN]"
                            };
                            let style = if kept_files.contains(&idx) {
                                Style::default().fg(Color::Green)
                            } else if e.is_noise {
                                Style::default().fg(Color::DarkGray)
                            } else {
                                Style::default().fg(Color::White)
                            };
                            ListItem::new(format!(
                                "{}  {:>9}  {}",
                                mark,
                                format_bytes(e.size_bytes),
                                e.rel_path.display()
                            ))
                            .style(style)
                        })
                        .collect();

                    let list = List::new(items)
                        .block(Block::default().borders(Borders::ALL).title(format!(
                            "Files ({} shown | h: toggle caches | Tab: Aliases)",
                            visible_indices.len()
                        )))
                        .highlight_style(
                            Style::default()
                                .bg(Color::DarkGray)
                                .add_modifier(Modifier::BOLD),
                        );
                    frame.render_stateful_widget(list, chunks[1], &mut file_state);
                }
                ActivePane::Aliases => {
                    let items: Vec<ListItem> = session
                        .aliases
                        .iter()
                        .enumerate()
                        .map(|(idx, a)| {
                            let mark = if kept_aliases.contains(&idx) {
                                "[KEEP]"
                            } else {
                                "[BURN]"
                            };
                            let style = if kept_aliases.contains(&idx) {
                                Style::default().fg(Color::Green)
                            } else {
                                Style::default().fg(Color::Yellow)
                            };
                            ListItem::new(format!(
                                "{}  {}  ({} | {})",
                                mark,
                                a.email,
                                a.provider,
                                a.domain.as_deref().unwrap_or("no-domain")
                            ))
                            .style(style)
                        })
                        .collect();

                    let list = List::new(items)
                        .block(Block::default().borders(Borders::ALL).title(format!(
                            "Burner Aliases ({} total | Tab: Files)",
                            session.aliases.len()
                        )))
                        .highlight_style(
                            Style::default()
                                .bg(Color::DarkGray)
                                .add_modifier(Modifier::BOLD),
                        );
                    frame.render_stateful_widget(list, chunks[1], &mut alias_state);
                }
            }

            let footer = Paragraph::new(
                " [↑/↓ or j/k] Move   [Space] Toggle KEEP/BURN   [Tab] Files/Aliases   [h] Caches   [Enter] Confirm & BURN   [q/Esc] Cancel",
            )
            .block(Block::default().borders(Borders::ALL));
            frame.render_widget(footer, chunks[2]);
        })?;

        if let Event::Key(key) = event::read()? {
            if key.kind != KeyEventKind::Press {
                continue;
            }
            match key.code {
                KeyCode::Char('q') | KeyCode::Esc => {
                    return Ok(AirlockSelection {
                        files_to_keep: Vec::new(),
                        alias_ids_to_keep: Vec::new(),
                        confirmed_burn: false,
                    });
                }
                KeyCode::Tab => {
                    active_pane = match active_pane {
                        ActivePane::Files => ActivePane::Aliases,
                        ActivePane::Aliases => ActivePane::Files,
                    };
                }
                KeyCode::Char('h') => {
                    show_noise = !show_noise;
                }
                KeyCode::Down | KeyCode::Char('j') => match active_pane {
                    ActivePane::Files => {
                        if !visible_indices.is_empty() {
                            let next = match file_state.selected() {
                                Some(i) if i + 1 < visible_indices.len() => i + 1,
                                _ => 0,
                            };
                            file_state.select(Some(next));
                        }
                    }
                    ActivePane::Aliases => {
                        if !session.aliases.is_empty() {
                            let next = match alias_state.selected() {
                                Some(i) if i + 1 < session.aliases.len() => i + 1,
                                _ => 0,
                            };
                            alias_state.select(Some(next));
                        }
                    }
                },
                KeyCode::Up | KeyCode::Char('k') => match active_pane {
                    ActivePane::Files => {
                        if !visible_indices.is_empty() {
                            let prev = match file_state.selected() {
                                Some(0) | None => visible_indices.len() - 1,
                                Some(i) => i - 1,
                            };
                            file_state.select(Some(prev));
                        }
                    }
                    ActivePane::Aliases => {
                        if !session.aliases.is_empty() {
                            let prev = match alias_state.selected() {
                                Some(0) | None => session.aliases.len() - 1,
                                Some(i) => i - 1,
                            };
                            alias_state.select(Some(prev));
                        }
                    }
                },
                KeyCode::Char(' ') => match active_pane {
                    ActivePane::Files => {
                        if let Some(sel) = file_state.selected() {
                            if let Some(&orig_idx) = visible_indices.get(sel) {
                                if !kept_files.remove(&orig_idx) {
                                    kept_files.insert(orig_idx);
                                }
                            }
                        }
                    }
                    ActivePane::Aliases => {
                        if let Some(sel) = alias_state.selected() {
                            if sel < session.aliases.len() && !kept_aliases.remove(&sel) {
                                kept_aliases.insert(sel);
                            }
                        }
                    }
                },
                KeyCode::Enter => {
                    let files_to_keep = kept_files
                        .into_iter()
                        .map(|idx| entries[idx].clone())
                        .collect();
                    let alias_ids_to_keep = kept_aliases
                        .into_iter()
                        .filter_map(|idx| session.aliases.get(idx).map(|a| a.id.clone()))
                        .collect();
                    return Ok(AirlockSelection {
                        files_to_keep,
                        alias_ids_to_keep,
                        confirmed_burn: true,
                    });
                }
                _ => {}
            }
        }
    }
}
