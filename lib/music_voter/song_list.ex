defmodule MusicVoter.SongList do
  @moduledoc """
  Holds the room's `MusicVoter.Queue` (songs, votes, comments and what is
  playing) and broadcasts the new queue to every listener after each change.

  Every change is saved through `MusicVoter.SongStore` and the saved queue is
  loaded again on start, so the room survives restarts and deploys.

  Options for `start_link/1`:

    * `:name` - registered name (default `MusicVoter.SongList`)
    * `:path` - DETS file to save to (default: the `:song_store_path` app
      config; `nil` keeps the queue in memory only)
  """
  use GenServer

  alias MusicVoter.{Queue, SongStore}

  @topic inspect(__MODULE__)

  # Client

  def start_link(opts \\ []) do
    {name, opts} = Keyword.pop(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  def subscribe, do: Phoenix.PubSub.subscribe(MusicVoter.PubSub, @topic)

  def queue(server \\ __MODULE__), do: GenServer.call(server, :queue)

  @doc "Returns `:added`, `:voted` or `:already_queued`."
  def add_song(server \\ __MODULE__, attrs, user),
    do: GenServer.call(server, {:add_song, attrs, user})

  def toggle_vote(server \\ __MODULE__, id, user),
    do: update(server, &Queue.toggle_vote(&1, id, user))

  def add_comment(server \\ __MODULE__, id, comment),
    do: update(server, &Queue.add_comment(&1, id, comment))

  def requeue(server \\ __MODULE__, id), do: update(server, &Queue.requeue(&1, id))
  def play(server \\ __MODULE__), do: update(server, &Queue.play/1)
  def stop(server \\ __MODULE__), do: update(server, &Queue.stop/1)
  def next(server \\ __MODULE__, from_id), do: update(server, &Queue.next(&1, from_id))
  def previous(server \\ __MODULE__), do: update(server, &Queue.previous/1)

  defp update(server, fun), do: GenServer.call(server, {:update, fun})

  # Server

  @impl true
  def init(opts) do
    # Trap exits so terminate/2 runs on shutdown and the DETS file is closed cleanly.
    Process.flag(:trap_exit, true)

    path =
      Keyword.get_lazy(opts, :path, fn -> Application.get_env(:music_voter, :song_store_path) end)

    store = SongStore.open(path)

    {:ok, %{queue: SongStore.load(store), store: store}}
  end

  @impl true
  def handle_call(:queue, _from, state), do: {:reply, state.queue, state}

  def handle_call({:update, fun}, _from, state) do
    {:reply, :ok, changed(state, fun.(state.queue))}
  end

  def handle_call({:add_song, attrs, user}, _from, state) do
    {result, new_queue} = Queue.add(state.queue, attrs, user)
    if result == :added, do: notify_slack(attrs, user)
    {:reply, result, changed(state, new_queue)}
  end

  @impl true
  def terminate(_reason, state), do: SongStore.close(state.store)

  defp changed(%{queue: queue} = state, queue), do: state

  defp changed(state, new_queue) do
    :ok = SongStore.save(state.store, new_queue)
    Phoenix.PubSub.broadcast(MusicVoter.PubSub, @topic, {__MODULE__, new_queue})
    %{state | queue: new_queue}
  end

  defp notify_slack(attrs, user) do
    if System.get_env("SLACK_WEBHOOK") do
      msg = "#{user.name} added: #{attrs.title} \n https://www.youtube.com/watch?v=#{attrs.vid}"
      # Don't block the room on a slow webhook.
      Task.start(fn -> MusicVoter.Slack.send_msg(msg) end)
    end
  end
end
