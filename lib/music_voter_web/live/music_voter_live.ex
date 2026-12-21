defmodule MusicVoterWeb.MusicVoterLive do
  use MusicVoterWeb, :live_view

  alias MusicVoter.{Comment, Queue, SongList, YouTube}
  alias MusicVoterWeb.{MusicVoterView, Presence}

  @presence_topic "room:"

  def render(assigns), do: MusicVoterView.render("index.html", assigns)

  def mount(_params, session, socket) do
    user = Map.fetch!(session, "user")

    if connected?(socket) do
      SongList.subscribe()
      MusicVoterWeb.Endpoint.subscribe(@presence_topic)
      # Keyed by user id, so several tabs from one person count once.
      Presence.track(self(), @presence_topic, to_string(user.id), %{name: user.name})
    end

    {:ok,
     socket
     |> assign(
       user: user,
       users: listeners(),
       search: nil,
       search_error: nil,
       open_comments: MapSet.new()
     )
     |> assign_queue(SongList.queue())}
  end

  ## Search

  def handle_event("search", %{"search" => %{"query" => query}}, socket) do
    case String.trim(query) do
      "" ->
        {:noreply, clear_search(socket)}

      query ->
        case YouTube.search(query) do
          {:ok, results} ->
            {:noreply, assign(socket, search: results, search_error: nil)}

          {:error, :quota} ->
            {:noreply,
             assign(socket,
               search: nil,
               search_error:
                 "Search is unavailable: today's YouTube search quota has been used up. Try again tomorrow."
             )}

          {:error, _} ->
            {:noreply,
             assign(socket,
               search: nil,
               search_error: "Search is unavailable right now. Try again in a moment."
             )}
        end
    end
  end

  def handle_event("clear_search", _, socket) do
    {:noreply, socket |> clear_search() |> push_event("reset-form", %{id: "search-form"})}
  end

  def handle_event("add", %{"vid" => vid}, socket) do
    case Enum.find(socket.assigns.search || [], &(&1.vid == vid)) do
      nil ->
        {:noreply, socket}

      result ->
        message =
          case SongList.add_song(result, socket.assigns.user) do
            :added -> "Added “#{result.title}”."
            :voted -> "“#{result.title}” was already in the queue, so we counted your vote."
            :already_queued -> "“#{result.title}” is already in the queue."
          end

        {:noreply,
         socket
         |> clear_search()
         |> put_flash(:info, message)
         |> push_event("reset-form", %{id: "search-form"})}
    end
  end

  ## Songs

  def handle_event("vote", %{"id" => id}, socket) do
    with_song_id(socket, id, &SongList.toggle_vote(&1, socket.assigns.user))
  end

  def handle_event("requeue", %{"id" => id}, socket) do
    with_song_id(socket, id, &SongList.requeue/1)
  end

  def handle_event("toggle_comments", %{"id" => id}, socket) do
    case parse_id(id) do
      nil ->
        {:noreply, socket}

      id ->
        open = socket.assigns.open_comments

        open =
          if MapSet.member?(open, id), do: MapSet.delete(open, id), else: MapSet.put(open, id)

        {:noreply, assign(socket, open_comments: open)}
    end
  end

  def handle_event("comment", %{"song_id" => id, "text" => text}, socket) do
    case {parse_id(id), String.trim(text)} do
      {nil, _} ->
        {:noreply, socket}

      {_, ""} ->
        {:noreply, socket}

      {id, text} ->
        SongList.add_comment(id, Comment.new(socket.assigns.user.name, text))
        {:noreply, push_event(socket, "reset-form", %{id: "comment-form-#{id}"})}
    end
  end

  ## Playback (shared by everyone in the room)

  def handle_event("play", _, socket) do
    SongList.play()
    {:noreply, socket}
  end

  def handle_event("stop", _, socket) do
    SongList.stop()
    {:noreply, socket}
  end

  def handle_event("previous", _, socket) do
    SongList.previous()
    {:noreply, socket}
  end

  # "next" comes from the button, "song_ended" from the player when a video
  # finishes or can't be played. Both carry the song the client was on, so
  # the room only advances once even when every listener reports the end.
  def handle_event(event, %{"id" => id}, socket) when event in ["next", "song_ended"] do
    with_song_id(socket, id, &SongList.next/1)
  end

  ## Broadcasts

  def handle_info({SongList, %Queue{} = queue}, socket) do
    {:noreply, assign_queue(socket, queue)}
  end

  def handle_info(%{event: "presence_diff"}, socket) do
    {:noreply, assign(socket, users: listeners())}
  end

  ## Helpers

  defp assign_queue(socket, queue) do
    now_playing = Queue.now_playing(queue)
    upcoming = Queue.upcoming(queue)

    assign(socket,
      now_playing: now_playing,
      upcoming: upcoming,
      played: Queue.played(queue),
      queued_vids: MapSet.new(Enum.map(List.wrap(now_playing) ++ upcoming, & &1.vid))
    )
  end

  defp clear_search(socket), do: assign(socket, search: nil, search_error: nil)

  defp with_song_id(socket, id, fun) do
    if id = parse_id(id), do: fun.(id)
    {:noreply, socket}
  end

  defp parse_id(id) when is_integer(id), do: id

  defp parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {int, ""} -> int
      _ -> nil
    end
  end

  defp parse_id(_), do: nil

  defp listeners do
    @presence_topic
    |> Presence.list()
    |> Enum.map(fn {_id, %{metas: [meta | _]}} -> meta.name end)
    |> Enum.sort_by(&String.downcase/1)
  end
end
