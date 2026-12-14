window.MathJax = {
  startup: { typeset: false },
  tex: {
    inlineMath: [['$', '$'], ['\\(', '\\)']],
    displayMath: [['$$', '$$'], ['\\[', '\\]']],
    packages: { '[-]': ['autoload', 'require', 'html'], '[+]': ['physics'] },
    tags: 'ams'
  },
  options: {
    enableMenu: false,
    ignoreHtmlClass: 'ignore-math',
    processHtmlClass: 'render-math'
  }
};

const markdown = window.markdownit({ html: false });
const escapeHTML = markdown.utils.escapeHtml;

function delimiterAt(source, start) {
  if (source.startsWith('$$', start)) return ['$$', '$$', true];
  if (source.startsWith('\\[', start)) return ['\\[', '\\]', true];
  if (source.startsWith('\\(', start)) return ['\\(', '\\)', false];
  if (source[start] === '$' && source[start - 1] !== '$' &&
      /\S/.test(source[start + 1] || '')) return ['$', '$', false];
  const environment = /^\\begin\{([a-zA-Z]+\*?)\}/.exec(source.slice(start));
  if (environment) return [environment[0], '\\end{' + environment[1] + '}', true];
}

function mathAt(source, start) {
  const delimiter = delimiterAt(source, start);
  if (!delimiter) return;
  const [open, close, display] = delimiter;
  let depth = 1;
  for (let index = start + open.length; index < source.length; index++) {
    if (!display && source[index] === '\n') return;
    if (open.startsWith('\\begin') && source.startsWith(open, index)) depth++;
    if (source.startsWith(close, index)) {
      if (open === '$' && (/\s/.test(source[index - 1]) ||
          /[\d$]/.test(source[index + 1] || '') || index === start + 1)) continue;
      if (--depth === 0) return { end: index + close.length, display };
    }
    if (source[index] === '\\') index++;
  }
}

markdown.inline.ruler.before('escape', 'math', (state, silent) => {
  const match = mathAt(state.src, state.pos);
  if (!match || match.end > state.posMax) return false;
  if (!silent) state.push('math_inline', '', 0).content = state.src.slice(state.pos, match.end);
  state.pos = match.end;
  return true;
});

markdown.block.ruler.before('paragraph', 'math', (state, start, end, silent) => {
  if (state.sCount[start] - state.blkIndent >= 4) return false;
  const first = state.bMarks[start] + state.tShift[start];
  const match = mathAt(state.src, first);
  if (!match?.display || match.end > state.eMarks[end - 1]) return false;
  let last = start;
  while (last < end && state.eMarks[last] < match.end) last++;
  if (state.src.slice(match.end, state.eMarks[last]).trim()) return false;
  if (silent) return true;
  state.line = last + 1;
  const token = state.push('math_block', '', 0);
  token.map = [start, state.line];
  token.content = state.getLines(start, state.line, state.blkIndent, false).trim();
  return true;
}, { alt: ['paragraph', 'reference', 'blockquote', 'list'] });

markdown.renderer.rules.math_inline = (tokens, index) =>
  '<span class="render-math">' + escapeHTML(tokens[index].content) + '</span>';
markdown.renderer.rules.math_block = (tokens, index, options, env, renderer) =>
  '<div class="math-block render-math"' + renderer.renderAttrs(tokens[index]) + '>' +
  escapeHTML(tokens[index].content) + '</div>\n';

markdown.core.ruler.after('inline', 'task_lists', ({ tokens, Token }) => {
  for (let index = 2; index < tokens.length; index++) {
    const inline = tokens[index];
    if (tokens[index - 2].type !== 'list_item_open' ||
        tokens[index - 1].type !== 'paragraph_open' || inline.type !== 'inline') continue;
    const marker = /^\[([ xX])\][ \t]+/.exec(inline.content);
    const first = inline.children?.[0];
    if (!marker || first?.type !== 'text' || !first.content.startsWith(marker[0])) continue;

    tokens[index - 2].attrJoin('class', 'task-list-item');
    first.content = first.content.slice(marker[0].length);
    const checkbox = new Token('task_checkbox', '', 0);
    checkbox.meta = { checked: marker[1] !== ' ' };
    inline.children.unshift(checkbox);
  }
});

markdown.renderer.rules.task_checkbox = (tokens, index) =>
  '<input type="checkbox" disabled' + (tokens[index].meta.checked ? ' checked' : '') + '> ';

markdown.core.ruler.push('source_lines', ({ tokens }) => {
  for (const token of tokens) {
    if (!token.map || token.hidden || token.type === 'inline') continue;
    token.attrSet('data-source-start', String(token.map[0]));
    token.attrSet('data-source-end', String(token.map[1]));
  }
});

const preview = document.getElementById('preview');
let latestMarkdown;
let timer;
let rendering = false;
let latestRevision = 0;
let displayedRevision = -1;

let hoveredBlock;

function sourceBlock(target) {
  return target.closest('a, input') ? null : target.closest('[data-source-start]');
}

function revealSource(block) {
  if (!block || displayedRevision !== latestRevision) return;
  window.webkit?.messageHandlers.revealSource?.postMessage({
    revision: displayedRevision,
    start: Number(block.dataset.sourceStart),
    end: Number(block.dataset.sourceEnd)
  });
}

preview.addEventListener('click', (event) => {
  if (window.getSelection()?.isCollapsed) revealSource(sourceBlock(event.target));
});

preview.addEventListener('pointermove', (event) => {
  const block = event.buttons === 0 ? sourceBlock(event.target) : null;
  if (hoveredBlock === block) return;
  hoveredBlock?.classList.remove('source-hover');
  block?.classList.add('source-hover');
  hoveredBlock = block;
});

preview.addEventListener('pointerleave', () => {
  hoveredBlock?.classList.remove('source-hover');
  hoveredBlock = null;
});

preview.addEventListener('keydown', (event) => {
  if (event.key === 'Enter' && event.target.matches('h1,h2,h3,h4,h5,h6')) {
    revealSource(sourceBlock(event.target));
  }
});

async function typesetPreview(source) {
  await MathJax.startup.promise;
  MathJax.typesetClear([preview]);
  MathJax.texReset();
  // MathJax 3 keeps user-defined TeX symbols across typesetting runs.
  const handlers = MathJax.startup.document.inputJax[0].parseOptions.handlers;
  for (const name of ['new-Command', 'new-Delimiter', 'new-Environment']) {
    handlers.retrieve(name)?.map.clear();
  }
  hoveredBlock = null;
  preview.innerHTML = markdown.render(source);
  await MathJax.typesetPromise([...preview.querySelectorAll('.render-math')]);
}

window.renderForPDF = async (source) => {
  await typesetPreview(source);
  for (const heading of preview.querySelectorAll('h1,h2,h3,h4,h5,h6')) {
    const paragraph = heading.nextElementSibling;
    if (paragraph?.tagName !== 'P') continue;
    const group = document.createElement('section');
    group.className = 'pdf-heading-group';
    heading.before(group);
    group.append(heading, paragraph);
  }
};

async function render() {
  if (rendering || displayedRevision === latestRevision) return;
  rendering = true;
  const source = latestMarkdown;
  const revision = latestRevision;
  const scrollTop = window.scrollY;
  try {
    await typesetPreview(source);
    for (const heading of preview.querySelectorAll('h1,h2,h3,h4,h5,h6')) {
      heading.tabIndex = 0;
    }
    window.scrollTo(0, scrollTop);
  } finally {
    displayedRevision = revision;
    rendering = false;
    if (latestRevision !== revision) scheduleRender();
  }
}

function scheduleRender() {
  clearTimeout(timer);
  timer = setTimeout(() => render().catch(console.error), 90);
}

window.updatePreview = (source, revision) => {
  latestMarkdown = source;
  latestRevision = revision;
  scheduleRender();
};
