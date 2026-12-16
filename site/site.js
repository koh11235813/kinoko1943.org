const root = document.documentElement;
const diagrams = [...document.querySelectorAll('code[data-lang="mermaid"]')].map((code) => {
  const pre = code.parentElement;
  pre.className = 'mermaid';
  return { pre, source: code.textContent };
});

function renderMermaid() {
  window.mermaid.initialize({ startOnLoad: false, theme: root.dataset.theme === 'light' ? 'default' : 'dark' });
  for (const d of diagrams) {
    d.pre.removeAttribute('data-processed');
    d.pre.textContent = d.source;
  }
  window.mermaid.run({ nodes: diagrams.map((d) => d.pre) });
}

if (diagrams.length) {
  const s = document.createElement('script');
  s.src = 'https://cdn.jsdelivr.net/npm/mermaid@11.12.0/dist/mermaid.min.js';
  s.onload = renderMermaid;
  document.head.append(s);
}

document.querySelector('.theme-toggle').addEventListener('click', () => {
  root.dataset.theme = root.dataset.theme === 'light' ? 'dark' : 'light';
  try { localStorage.setItem('theme', root.dataset.theme); } catch (e) {}
  if (window.mermaid) renderMermaid();
});

const toggleSidebar = () => root.classList.toggle('sidebar-open');
document.querySelector('.menu-toggle').addEventListener('click', toggleSidebar);
document.querySelector('.scrim').addEventListener('click', toggleSidebar);
