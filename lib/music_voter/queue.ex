defmodule MusicVoter.Queue do
  @moduledoc """
  Pure data structure for the shared room: the songs, what is playing now,
  and what has already been played.

  Upcoming songs are ordered by score (ties broken by the order they were
  added). The song that is playing is pinned and played songs move to the
  history, so votes never reshuffle what plays now or what has played.
  """
  alias MusicVoter.Song

  defstruct songs: [], now_playing: nil, history: []

  @type t :: %__MODULE__{songs: [Song.t()], now_playing: integer() | nil, history: [integer()]}

  def new, do: %__MODULE__{}

  ## Reading

  def now_playing(%__MODULE__{now_playing: nil}), do: nil
  def now_playing(%__MODULE__{} = q), do: find(q, q.now_playing)

  def upcoming(%__MODULE__{} = q) do
    q.songs
    |> Enum.reject(&(&1.id == q.now_playing or &1.id in q.history))
    |> Enum.sort_by(&{-Song.score(&1), &1.id})
  end

  @doc "Played songs, most recent first."
  def played(%__MODULE__{} = q), do: Enum.map(q.history, &find(q, &1))

  def find(%__MODULE__{songs: songs}, id), do: Enum.find(songs, &(&1.id == id))

  def find_by_vid(%__MODULE__{songs: songs}, vid), do: Enum.find(songs, &(&1.vid == vid))

  ## Songs and votes

  @doc """
  Adds a song. If the video is already in the room, the adder's vote is
  counted instead (and a played song goes back into the queue).

  Returns `{result, queue}` where result is `:added`, `:voted` or `:already_queued`.
  """
  def add(%__MODULE__{} = q, attrs, user) do
    case find_by_vid(q, attrs.vid) do
      nil ->
        # Ids come from the queue, not the VM, so they stay unique after a
        # restart reloads saved songs.
        song = %{Song.new(attrs, user) | id: next_id(q)}
        {:added, %{q | songs: q.songs ++ [song]}}

      %Song{id: id} = existing ->
        q = requeue(q, id)

        if Song.voted?(existing, user) do
          {:already_queued, q}
        else
          {:voted, update_song(q, id, &%{&1 | votes: Map.put(&1.votes, user.id, user.name)})}
        end
    end
  end

  def toggle_vote(%__MODULE__{} = q, id, user) do
    update_song(q, id, fn song ->
      if Song.voted?(song, user),
        do: %{song | votes: Map.delete(song.votes, user.id)},
        else: %{song | votes: Map.put(song.votes, user.id, user.name)}
    end)
  end

  def add_comment(%__MODULE__{} = q, id, comment) do
    update_song(q, id, &%{&1 | comments: &1.comments ++ [comment]})
  end

  @doc "Moves a played song back into the upcoming queue."
  def requeue(%__MODULE__{} = q, id), do: %{q | history: List.delete(q.history, id)}

  ## Playback

  @doc "Starts the top upcoming song, unless something is already playing."
  def play(%__MODULE__{now_playing: nil} = q) do
    case upcoming(q) do
      [next | _] -> %{q | now_playing: next.id}
      [] -> q
    end
  end

  def play(q), do: q

  def stop(%__MODULE__{} = q), do: %{q | now_playing: nil}

  @doc """
  Marks the current song as played and starts the top upcoming song.

  `from_id` is the song the caller thinks is playing. If it no longer is
  (another listener already skipped, or several players reported the end
  of the same song), nothing changes.
  """
  def next(%__MODULE__{now_playing: id} = q, from_id) when not is_nil(id) and id == from_id do
    %{q | now_playing: nil, history: [id | q.history]} |> play()
  end

  def next(q, _from_id), do: q

  @doc "Goes back to the last played song; the current one returns to the queue."
  def previous(%__MODULE__{history: [last | rest]} = q),
    do: %{q | now_playing: last, history: rest}

  def previous(q), do: q

  defp next_id(%__MODULE__{songs: []}), do: 1

  defp next_id(%__MODULE__{songs: songs}),
    do: songs |> Enum.map(& &1.id) |> Enum.max() |> Kernel.+(1)

  defp update_song(q, id, fun) do
    %{q | songs: Enum.map(q.songs, fn song -> if song.id == id, do: fun.(song), else: song end)}
  end
end
