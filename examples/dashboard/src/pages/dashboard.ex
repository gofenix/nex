defmodule Dashboard.Pages.Dashboard do
  use Nex
  alias Dashboard.{Accounts, Workspace}

  def mount(req) do
    user = Accounts.current_user()
    {:ok, projects} = Workspace.list_projects(user["id"])

    project =
      Enum.find(projects, List.first(projects), &(to_string(&1["id"]) == req.query["project"]))

    {:ok, tasks} =
      if project, do: Workspace.list_tasks(user["id"], project["id"]), else: {:ok, []}

    %{
      title: "Projects",
      current_user: user,
      flash: Flash.pop_all(),
      projects: projects,
      project: project,
      tasks: tasks,
      completed: Enum.count(tasks, &(&1["completed"] == 1))
    }
  end

  def render(assigns) do
    ~H"""
    <h1>Projects</h1>
    <p class="muted">{@current_user["name"]} · {@current_user["email"]}</p>
    <Dashboard.Components.Flash.messages flash={@flash} />
    <div class="workspace">
      <section class="card">
        <h2>Active projects <small>{length(@projects)}</small></h2>
        <form action="/api/create_project" method="post" class="new-project">
          <input type="text" name="name" aria-label="Project name" placeholder="Project name" minlength="2" required />
          <select name="plan" aria-label="Project plan">
            <option value="starter">Starter</option>
            <option value="growth">Growth</option>
            <option value="scale">Scale</option>
          </select>
          <button class="primary">Create project</button>
        </form>
        <p :if={@projects == []} class="muted">No projects yet. Create a project to start adding tasks.</p>
        <ul>
          <li :for={project <- @projects}>
            <a href={"/dashboard?project=#{project["id"]}"} aria-current={if project == @project, do: "page"}>
              {project["name"]}
              <small>{String.capitalize(project["plan"])}</small>
            </a>
            <form action="/api/archive_project" method="post">
              <input type="hidden" name="project_id" value={project["id"]} />
              <button aria-label={"Archive #{project["name"]}"}>Archive</button>
            </form>
          </li>
        </ul>
      </section>
      <section class="card">
        <h2>Tasks <small>{@completed}/{length(@tasks)} complete</small></h2>
        <p :if={!@project} class="muted">Tasks appear here when you have a project.</p>
        <div :if={@project}>
          <p>{@project["name"]}</p>
          <form action="/api/create_task" method="post">
            <input type="hidden" name="project_id" value={@project["id"]} />
            <input type="text" name="title" aria-label="Task title" placeholder="Task title" maxlength="200" required />
            <button class="primary">Add task</button>
          </form>
          <p :if={@tasks == []} class="muted">No tasks yet. Add the first task for this project.</p>
          <ul>
            <li :for={task <- @tasks}>
              <span :if={task["completed"] == 0}>{task["title"]}</span>
              <del :if={task["completed"] == 1} class="muted">{task["title"]}</del>
              <form :if={task["completed"] == 0} action="/api/complete_task" method="post">
                <input type="hidden" name="project_id" value={@project["id"]} />
                <input type="hidden" name="task_id" value={task["id"]} />
                <button aria-label={"Complete #{task["title"]}"}>Complete</button>
              </form>
            </li>
          </ul>
        </div>
      </section>
    </div>
    """
  end
end
