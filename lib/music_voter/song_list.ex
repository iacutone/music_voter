defmodule MusicVoter.SongList do
  @moduledoc """
  Holds the room's songs. Every change is saved through
  `MusicVoter.SongStore`, and the saved songs are loaded again on start, so
  the queue survives restarts and deploys.

  Options for `start_link/1`:

    * `:name` - registered name (default `MusicVoter.SongList`)
    * `:path` - DETS file to save to (default: the `:song_store_path`
      app config; `nil` keeps songs in memory only)
  """
  use GenServer

  alias MusicVoter.SongStore

  @topic inspect(__MODULE__)

  # Client

  def start_link(opts \\ []) do
    {name, opts} = Keyword.pop(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  def increment_score(pid, id, socket) do
    GenServer.cast(pid, {:increment_score, id, socket})
  end

  def add_song(pid, song, socket) do
    GenServer.cast(pid, {:add_song, song, socket})
  end

  def add_comment(pid, id, comment, socket) do
    GenServer.cast(pid, {:add_comment, id, comment, socket})
  end

  def songs(pid) do
    songs = GenServer.call(pid, :view)
    songs = Enum.sort_by(songs, & &1.score)
    Enum.reverse(songs)
  end

  # Server

  @impl true
  def init(opts) do
    # Trap exits so terminate/2 runs on shutdown and the DETS file is closed cleanly.
    Process.flag(:trap_exit, true)

    path =
      Keyword.get_lazy(opts, :path, fn -> Application.get_env(:music_voter, :song_store_path) end)

    store = SongStore.open(path)

    {:ok, %{songs: SongStore.load(store), store: store}}
  end

  @impl true
  def handle_cast({:increment_score, id, socket}, state) do
    updated_list =
      Enum.map(state.songs, fn %MusicVoter.Song{} = song ->
        if song.id == id do
          %MusicVoter.Song{
            song
            | score: song.score + 1,
              votes: [socket.assigns.user.id | song.votes]
          }
        else
          song
        end
      end)

    {:noreply, changed(state, updated_list)}
  end

  def handle_cast({:add_comment, id, comment, _socket}, state) do
    updated_list =
      Enum.map(state.songs, fn %MusicVoter.Song{} = song ->
        if song.id == id do
          %MusicVoter.Song{song | comments: [comment | song.comments]}
        else
          song
        end
      end)

    {:noreply, changed(state, updated_list)}
  end

  def handle_cast({:add_song, song, socket}, state) do
    if System.get_env("SLACK_WEBHOOK") do
      name = socket.assigns.user.name
      msg = "#{name} added: #{song.title} \n #{song.url}"
      MusicVoter.Slack.send_msg(msg)
    end

    {:noreply, changed(state, [song | state.songs])}
  end

  @impl true
  def handle_call(:view, _from, state) do
    {:reply, state.songs, state}
  end

  @impl true
  def terminate(_reason, state) do
    SongStore.close(state.store)
  end

  def subscribe do
    Phoenix.PubSub.subscribe(MusicVoter.PubSub, @topic)
  end

  defp changed(state, songs) do
    :ok = SongStore.save(state.store, songs)
    Phoenix.PubSub.broadcast(MusicVoter.PubSub, @topic, {__MODULE__})
    %{state | songs: songs}
  end
end
