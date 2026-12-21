defmodule MusicVoter.SongList do
  @moduledoc """
  Holds the room's `MusicVoter.Queue` (songs, votes, comments and what is
  playing) and broadcasts the new queue to every listener after each change.
  """
  use GenServer

  alias MusicVoter.Queue

  @topic inspect(__MODULE__)

  # Client

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, :ok, name: Keyword.get(opts, :name, __MODULE__))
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
  def init(:ok), do: {:ok, Queue.new()}

  @impl true
  def handle_call(:queue, _from, queue), do: {:reply, queue, queue}

  def handle_call({:update, fun}, _from, queue) do
    {:reply, :ok, changed(queue, fun.(queue))}
  end

  def handle_call({:add_song, attrs, user}, _from, queue) do
    {result, new_queue} = Queue.add(queue, attrs, user)
    if result == :added, do: notify_slack(attrs, user)
    {:reply, result, changed(queue, new_queue)}
  end

  defp changed(old, old), do: old

  defp changed(_old, new) do
    Phoenix.PubSub.broadcast(MusicVoter.PubSub, @topic, {__MODULE__, new})
    new
  end

  defp notify_slack(attrs, user) do
    if System.get_env("SLACK_WEBHOOK") do
      msg = "#{user.name} added: #{attrs.title} \n https://www.youtube.com/watch?v=#{attrs.vid}"
      # Don't block the room on a slow webhook.
      Task.start(fn -> MusicVoter.Slack.send_msg(msg) end)
    end
  end
end
