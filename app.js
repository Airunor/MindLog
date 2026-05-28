const STORAGE_KEY = "mindlog.mvp.v1";

const state = {
  data: loadData(),
  workspaceId: null,
  moduleId: null,
  search: "",
  map: {
    scale: 1,
    x: 0,
    y: 0,
    dragging: false,
    startX: 0,
    startY: 0,
  },
};

const els = {
  workspaceList: document.querySelector("#workspaceList"),
  workspaceSearch: document.querySelector("#workspaceSearch"),
  workspaceTitle: document.querySelector("#workspaceTitle"),
  workspaceDescription: document.querySelector("#workspaceDescription"),
  createWorkspaceButton: document.querySelector("#createWorkspaceButton"),
  deleteWorkspaceButton: document.querySelector("#deleteWorkspaceButton"),
  workspaceDialog: document.querySelector("#workspaceDialog"),
  confirmWorkspaceButton: document.querySelector("#confirmWorkspaceButton"),
  newWorkspaceName: document.querySelector("#newWorkspaceName"),
  newWorkspaceDescription: document.querySelector("#newWorkspaceDescription"),
  moduleList: document.querySelector("#moduleList"),
  createModuleButton: document.querySelector("#createModuleButton"),
  duplicateModuleButton: document.querySelector("#duplicateModuleButton"),
  deleteModuleButton: document.querySelector("#deleteModuleButton"),
  saveModuleButton: document.querySelector("#saveModuleButton"),
  moduleTitleInput: document.querySelector("#moduleTitleInput"),
  moduleTypeInput: document.querySelector("#moduleTypeInput"),
  moduleColorInput: document.querySelector("#moduleColorInput"),
  modulePinnedInput: document.querySelector("#modulePinnedInput"),
  moduleTagsInput: document.querySelector("#moduleTagsInput"),
  moduleContentInput: document.querySelector("#moduleContentInput"),
  mindMap: document.querySelector("#mindMap"),
  mapStage: document.querySelector("#mapStage"),
  zoomInButton: document.querySelector("#zoomInButton"),
  zoomOutButton: document.querySelector("#zoomOutButton"),
  resetMapButton: document.querySelector("#resetMapButton"),
};

function loadData() {
  const raw = localStorage.getItem(STORAGE_KEY);
  if (raw) {
    try {
      return JSON.parse(raw);
    } catch {
      localStorage.removeItem(STORAGE_KEY);
    }
  }

  const now = new Date().toISOString();
  const workspaceId = crypto.randomUUID();
  const modules = [
    makeModule(workspaceId, "机器学习", "note", "#146c5f", ["学习路线"], "# 机器学习\n- 数据清洗\n- 特征工程\n- XGBoost\n\n> 用模块把知识拆开，再让导图自动长出来。"),
    makeModule(workspaceId, "数据清洗", "research", "#4f8cff", ["机器学习", "数据"], "缺失值、异常值、重复样本、字段标准化。"),
    makeModule(workspaceId, "特征工程", "idea", "#f0a12b", ["机器学习", "数据"], "构造特征、选择特征、编码类别变量。"),
    makeModule(workspaceId, "XGBoost", "note", "#8d5cf6", ["机器学习", "模型"], "适合结构化数据的梯度提升树模型。"),
  ];

  return {
    workspaces: [
      {
        id: workspaceId,
        name: "机器学习学习日志",
        description: "用模块记录学习过程，并自动生成知识结构。",
        createdAt: now,
        updatedAt: now,
        lastOpenedAt: now,
      },
    ],
    modules,
    tags: uniqueTags(modules),
    relations: [],
  };
}

function saveData() {
  localStorage.setItem(STORAGE_KEY, JSON.stringify(state.data));
}

function makeModule(workspaceId, title = "未命名模块", type = "note", color = "#4f8cff", tags = [], content = "") {
  const now = new Date().toISOString();
  return {
    id: crypto.randomUUID(),
    workspaceId,
    title,
    content,
    type,
    color,
    pinned: false,
    sortOrder: Date.now(),
    tags,
    createdAt: now,
    updatedAt: now,
  };
}

function uniqueTags(modules) {
  const names = new Set(modules.flatMap((module) => module.tags));
  return Array.from(names).map((name) => ({
    id: crypto.randomUUID(),
    name,
  }));
}

function currentWorkspace() {
  return state.data.workspaces.find((workspace) => workspace.id === state.workspaceId) ?? null;
}

function currentModules() {
  return state.data.modules
    .filter((module) => module.workspaceId === state.workspaceId)
    .sort((a, b) => Number(b.pinned) - Number(a.pinned) || a.sortOrder - b.sortOrder);
}

function currentModule() {
  return state.data.modules.find((module) => module.id === state.moduleId) ?? null;
}

function formatDate(value) {
  return new Intl.DateTimeFormat("zh-CN", {
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  }).format(new Date(value));
}

function selectWorkspace(id) {
  state.workspaceId = id;
  const workspace = currentWorkspace();
  if (workspace) {
    workspace.lastOpenedAt = new Date().toISOString();
    state.moduleId = currentModules()[0]?.id ?? null;
  }
  saveData();
  render();
}

function selectModule(id) {
  state.moduleId = id;
  fillEditor();
  renderModules();
  renderMap();
}

function createWorkspace() {
  const name = els.newWorkspaceName.value.trim();
  if (!name) return;

  const now = new Date().toISOString();
  const workspace = {
    id: crypto.randomUUID(),
    name,
    description: els.newWorkspaceDescription.value.trim(),
    createdAt: now,
    updatedAt: now,
    lastOpenedAt: now,
  };

  state.data.workspaces.unshift(workspace);
  state.workspaceId = workspace.id;
  state.moduleId = null;
  saveData();
  els.newWorkspaceName.value = "";
  els.newWorkspaceDescription.value = "";
  render();
}

function deleteWorkspace() {
  const workspace = currentWorkspace();
  if (!workspace) return;
  const ok = confirm(`删除工作区「${workspace.name}」？相关模块也会删除。`);
  if (!ok) return;

  state.data.workspaces = state.data.workspaces.filter((item) => item.id !== workspace.id);
  state.data.modules = state.data.modules.filter((item) => item.workspaceId !== workspace.id);
  state.workspaceId = state.data.workspaces[0]?.id ?? null;
  state.moduleId = state.workspaceId ? currentModules()[0]?.id ?? null : null;
  saveData();
  render();
}

function createModule() {
  if (!state.workspaceId) return;
  const module = makeModule(state.workspaceId);
  state.data.modules.push(module);
  state.moduleId = module.id;
  saveData();
  render();
  els.moduleTitleInput.focus();
}

function saveModuleFromEditor() {
  const module = currentModule();
  const workspace = currentWorkspace();
  if (!module || !workspace) return;

  module.title = els.moduleTitleInput.value.trim() || "未命名模块";
  module.type = els.moduleTypeInput.value;
  module.color = els.moduleColorInput.value;
  module.pinned = els.modulePinnedInput.checked;
  module.tags = els.moduleTagsInput.value
    .split(/[,，]/)
    .map((tag) => tag.trim())
    .filter(Boolean);
  module.content = els.moduleContentInput.value;
  module.updatedAt = new Date().toISOString();
  workspace.updatedAt = module.updatedAt;
  workspace.lastOpenedAt = module.updatedAt;
  state.data.tags = uniqueTags(state.data.modules);
  saveData();
  render();
}

function deleteModule() {
  const module = currentModule();
  if (!module) return;
  const ok = confirm(`删除模块「${module.title}」？`);
  if (!ok) return;

  state.data.modules = state.data.modules.filter((item) => item.id !== module.id);
  state.moduleId = currentModules()[0]?.id ?? null;
  saveData();
  render();
}

function duplicateModule() {
  const module = currentModule();
  if (!module) return;

  const clone = {
    ...module,
    id: crypto.randomUUID(),
    title: `${module.title} 副本`,
    pinned: false,
    sortOrder: Date.now(),
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString(),
  };

  state.data.modules.push(clone);
  state.moduleId = clone.id;
  saveData();
  render();
}

function fillEditor() {
  const module = currentModule();
  const disabled = !module;
  [
    els.moduleTitleInput,
    els.moduleTypeInput,
    els.moduleColorInput,
    els.modulePinnedInput,
    els.moduleTagsInput,
    els.moduleContentInput,
    els.saveModuleButton,
    els.duplicateModuleButton,
    els.deleteModuleButton,
  ].forEach((el) => {
    el.disabled = disabled;
  });

  if (!module) {
    els.moduleTitleInput.value = "";
    els.moduleTypeInput.value = "note";
    els.moduleColorInput.value = "#4f8cff";
    els.modulePinnedInput.checked = false;
    els.moduleTagsInput.value = "";
    els.moduleContentInput.value = "";
    return;
  }

  els.moduleTitleInput.value = module.title;
  els.moduleTypeInput.value = module.type;
  els.moduleColorInput.value = module.color;
  els.modulePinnedInput.checked = module.pinned;
  els.moduleTagsInput.value = module.tags.join(", ");
  els.moduleContentInput.value = module.content;
}

function render() {
  if (!state.workspaceId && state.data.workspaces.length) {
    state.workspaceId = [...state.data.workspaces].sort((a, b) => new Date(b.lastOpenedAt) - new Date(a.lastOpenedAt))[0].id;
    state.moduleId = currentModules()[0]?.id ?? null;
  }

  renderWorkspaces();
  renderWorkspaceHeader();
  renderModules();
  fillEditor();
  renderMap();
}

function renderWorkspaces() {
  const query = state.search.toLowerCase();
  const workspaces = state.data.workspaces
    .filter((workspace) => `${workspace.name} ${workspace.description}`.toLowerCase().includes(query))
    .sort((a, b) => new Date(b.lastOpenedAt) - new Date(a.lastOpenedAt));

  if (!workspaces.length) {
    els.workspaceList.innerHTML = `<div class="empty-state">没有匹配的工作区。</div>`;
    return;
  }

  els.workspaceList.innerHTML = workspaces
    .map((workspace) => {
      const count = state.data.modules.filter((module) => module.workspaceId === workspace.id).length;
      return `
        <button class="workspace-card ${workspace.id === state.workspaceId ? "active" : ""}" data-workspace-id="${workspace.id}" type="button">
          <strong>${escapeHtml(workspace.name)}</strong>
          <p>${escapeHtml(workspace.description || "没有描述")}</p>
          <small>${count} 个模块 · 最近 ${formatDate(workspace.lastOpenedAt)}</small>
        </button>
      `;
    })
    .join("");
}

function renderWorkspaceHeader() {
  const workspace = currentWorkspace();
  els.createModuleButton.disabled = !workspace;
  els.deleteWorkspaceButton.disabled = !workspace;

  if (!workspace) {
    els.workspaceTitle.textContent = "未选择工作区";
    els.workspaceDescription.textContent = "创建或选择一个工作区开始记录。";
    return;
  }

  els.workspaceTitle.textContent = workspace.name;
  els.workspaceDescription.textContent = workspace.description || "麦咯~要长脑子了！";
}

function renderModules() {
  const modules = currentModules();
  if (!modules.length) {
    els.moduleList.innerHTML = `<div class="empty-state">还没有模块，点右上角 + 创建第一条记录。</div>`;
    return;
  }

  els.moduleList.innerHTML = modules
    .map((module) => `
      <article class="module-card ${module.id === state.moduleId ? "active" : ""}" style="--module-color:${module.color}" data-module-id="${module.id}" draggable="true">
        <strong>${module.pinned ? "★ " : ""}${escapeHtml(module.title)}</strong>
        <p>${escapeHtml(summary(module.content))}</p>
        <div class="tag-row">${module.tags.map((tag) => `<span class="tag">${escapeHtml(tag)}</span>`).join("")}</div>
        <small>${typeLabel(module.type)} · ${formatDate(module.updatedAt)}</small>
      </article>
    `)
    .join("");
}

function typeLabel(type) {
  const labels = {
    note: "笔记",
    idea: "灵感",
    task: "任务",
    bug: "Bug",
    research: "研究",
  };
  return labels[type] ?? "模块";
}

function summary(content) {
  const text = content.replace(/[#>*`\-\[\]]/g, "").replace(/\s+/g, " ").trim();
  return text.slice(0, 72) || "没有内容摘要";
}

function buildMindMap() {
  const workspace = currentWorkspace();
  const modules = currentModules();
  if (!workspace || !modules.length) {
    return { root: workspace?.name ?? "MindLog", groups: [] };
  }

  const tagGroups = new Map();
  modules.forEach((module) => {
    const tags = module.tags.length ? module.tags : ["未分类"];
    tags.forEach((tag) => {
      if (!tagGroups.has(tag)) tagGroups.set(tag, []);
      tagGroups.get(tag).push(module);
    });
  });

  modules.forEach((module) => {
    const words = keywordSet(`${module.title} ${module.content}`);
    modules.forEach((other) => {
      if (module.id === other.id) return;
      const overlap = [...words].filter((word) => keywordSet(`${other.title} ${other.content}`).has(word));
      if (overlap.length >= 2) {
        const key = `关键词：${overlap[0]}`;
        if (!tagGroups.has(key)) tagGroups.set(key, []);
        tagGroups.get(key).push(module, other);
      }
    });
  });

  return {
    root: workspace.name,
    groups: Array.from(tagGroups.entries())
      .map(([tag, items]) => ({
        tag,
        modules: Array.from(new Map(items.map((module) => [module.id, module])).values()),
      }))
      .sort((a, b) => b.modules.length - a.modules.length || a.tag.localeCompare(b.tag, "zh-CN")),
  };
}

function keywordSet(text) {
  return new Set(
    text
      .toLowerCase()
      .replace(/[^\p{L}\p{N}\s]/gu, " ")
      .split(/\s+/)
      .filter((word) => word.length >= 2)
  );
}

function renderMap() {
  const map = buildMindMap();
  const width = Math.max(els.mapStage.clientWidth, 720);
  const height = Math.max(els.mapStage.clientHeight, 520);

  if (!currentWorkspace()) {
    els.mindMap.setAttribute("viewBox", `0 0 ${width} ${height}`);
    els.mindMap.innerHTML = `<text x="32" y="56" fill="#62706c" font-size="16">创建工作区后生成导图</text>`;
    return;
  }

  const root = { x: 60, y: height / 2 - 28, w: 160, h: 56, label: map.root, className: "root" };
  const groups = map.groups.slice(0, 9);
  const groupGap = Math.max(88, (height - 120) / Math.max(groups.length, 1));
  const links = [];
  const nodes = [root];

  groups.forEach((group, groupIndex) => {
    const groupNode = {
      x: 300,
      y: 60 + groupIndex * groupGap,
      w: 150,
      h: 46,
      label: group.tag,
      className: "group",
    };
    nodes.push(groupNode);
    links.push([root, groupNode]);

    group.modules.slice(0, 5).forEach((module, index) => {
      const moduleNode = {
        x: 540 + index * 32,
        y: groupNode.y + index * 54 - Math.min(group.modules.length - 1, 4) * 17,
        w: 158,
        h: 42,
        label: module.title,
        moduleId: module.id,
        color: module.color,
        className: module.id === state.moduleId ? "active-module" : "module",
      };
      nodes.push(moduleNode);
      links.push([groupNode, moduleNode]);
    });
  });

  const contentWidth = Math.max(width, ...nodes.map((node) => node.x + node.w + 60));
  const contentHeight = Math.max(height, ...nodes.map((node) => node.y + node.h + 60));
  els.mindMap.setAttribute(
    "viewBox",
    `${-state.map.x} ${-state.map.y} ${contentWidth / state.map.scale} ${contentHeight / state.map.scale}`
  );

  els.mindMap.innerHTML = `
    <g>
      ${links.map(([from, to]) => linkPath(from, to)).join("")}
      ${nodes.map(nodeSvg).join("")}
    </g>
  `;
}

function linkPath(from, to) {
  const x1 = from.x + from.w;
  const y1 = from.y + from.h / 2;
  const x2 = to.x;
  const y2 = to.y + to.h / 2;
  const mid = (x1 + x2) / 2;
  return `<path class="map-link" d="M ${x1} ${y1} C ${mid} ${y1}, ${mid} ${y2}, ${x2} ${y2}"></path>`;
}

function nodeSvg(node) {
  const label = fitLabel(node.label, node.w);
  const stroke = node.color || (node.className === "active-module" ? "#f0a12b" : "#146c5f");
  return `
    <g class="map-node ${node.className}" data-module-id="${node.moduleId || ""}" transform="translate(${node.x}, ${node.y})">
      <rect width="${node.w}" height="${node.h}" stroke="${stroke}"></rect>
      <text x="${node.w / 2}" y="${node.h / 2 + 5}" text-anchor="middle">${escapeHtml(label)}</text>
    </g>
  `;
}

function fitLabel(label, width) {
  const max = Math.max(4, Math.floor(width / 13));
  return label.length > max ? `${label.slice(0, max - 1)}…` : label;
}

function escapeHtml(value) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}

function handleDragSort(event) {
  const dragging = document.querySelector(".module-card.dragging");
  const target = event.target.closest(".module-card");
  if (!dragging || !target || dragging === target) return;

  const draggingModule = state.data.modules.find((module) => module.id === dragging.dataset.moduleId);
  const targetModule = state.data.modules.find((module) => module.id === target.dataset.moduleId);
  if (!draggingModule || !targetModule) return;

  const temp = draggingModule.sortOrder;
  draggingModule.sortOrder = targetModule.sortOrder;
  targetModule.sortOrder = temp;
  saveData();
  renderModules();
}

els.createWorkspaceButton.addEventListener("click", () => els.workspaceDialog.showModal());
els.confirmWorkspaceButton.addEventListener("click", createWorkspace);
els.deleteWorkspaceButton.addEventListener("click", deleteWorkspace);
els.workspaceSearch.addEventListener("input", (event) => {
  state.search = event.target.value;
  renderWorkspaces();
});

els.workspaceList.addEventListener("click", (event) => {
  const card = event.target.closest("[data-workspace-id]");
  if (card) selectWorkspace(card.dataset.workspaceId);
});

els.createModuleButton.addEventListener("click", createModule);
els.saveModuleButton.addEventListener("click", saveModuleFromEditor);
els.deleteModuleButton.addEventListener("click", deleteModule);
els.duplicateModuleButton.addEventListener("click", duplicateModule);

els.moduleList.addEventListener("click", (event) => {
  const card = event.target.closest("[data-module-id]");
  if (card) selectModule(card.dataset.moduleId);
});

els.moduleList.addEventListener("dragstart", (event) => {
  const card = event.target.closest(".module-card");
  if (card) card.classList.add("dragging");
});

els.moduleList.addEventListener("dragend", (event) => {
  const card = event.target.closest(".module-card");
  if (card) card.classList.remove("dragging");
});

els.moduleList.addEventListener("dragover", (event) => {
  event.preventDefault();
  handleDragSort(event);
});

document.querySelectorAll(".tab-button").forEach((button) => {
  button.addEventListener("click", () => {
    document.querySelectorAll(".tab-button").forEach((item) => item.classList.remove("active"));
    document.querySelectorAll(".panel").forEach((item) => item.classList.remove("active"));
    button.classList.add("active");
    document.querySelector(`[data-panel="${button.dataset.tab}"]`).classList.add("active");
    renderMap();
  });
});

els.zoomInButton.addEventListener("click", () => {
  state.map.scale = Math.min(2.2, state.map.scale + 0.15);
  renderMap();
});

els.zoomOutButton.addEventListener("click", () => {
  state.map.scale = Math.max(0.55, state.map.scale - 0.15);
  renderMap();
});

els.resetMapButton.addEventListener("click", () => {
  state.map = { ...state.map, scale: 1, x: 0, y: 0 };
  renderMap();
});

els.mindMap.addEventListener("click", (event) => {
  const node = event.target.closest("[data-module-id]");
  if (node?.dataset.moduleId) selectModule(node.dataset.moduleId);
});

els.mindMap.addEventListener("pointerdown", (event) => {
  state.map.dragging = true;
  state.map.startX = event.clientX;
  state.map.startY = event.clientY;
  els.mindMap.setPointerCapture(event.pointerId);
});

els.mindMap.addEventListener("pointermove", (event) => {
  if (!state.map.dragging) return;
  state.map.x -= (event.clientX - state.map.startX) / state.map.scale;
  state.map.y -= (event.clientY - state.map.startY) / state.map.scale;
  state.map.startX = event.clientX;
  state.map.startY = event.clientY;
  renderMap();
});

els.mindMap.addEventListener("pointerup", () => {
  state.map.dragging = false;
});

window.addEventListener("resize", renderMap);

document.querySelector('[data-panel="modules"]').classList.add("active");
render();
