defmodule MusicVoterWeb.MusicVoterView do
  use MusicVoterWeb, :view

  alias MusicVoter.Song

  @doc """
  Shared playback controls. Expects `now_playing` (a song or nil),
  `can_play` (anything upcoming) and `has_previous` (anything played).
  """
  def controls(assigns) do
    ~H"""
    <div id="controls" class="controls" role="group" aria-label="Playback controls">
      <button
        type="button"
        class="button-outline"
        phx-click="previous"
        disabled={!@has_previous}
        aria-label="Previous song"
      >
        ⏮ Previous
      </button>
      <%= if @now_playing do %>
        <button type="button" phx-click="stop" aria-label="Stop">■ Stop</button>
      <% else %>
        <button type="button" phx-click="play" disabled={!@can_play} aria-label="Play">
          ▶ Play
        </button>
      <% end %>
      <button
        :if={@now_playing}
        type="button"
        class="button-outline"
        phx-click="next"
        phx-value-id={@now_playing.id}
        aria-label="Next song"
      >
        Next ⏭
      </button>
    </div>
    """
  end

  def vote_button(assigns) do
    assigns = assign(assigns, :voted, Song.voted?(assigns.song, assigns.user))

    ~H"""
    <button
      type="button"
      class={["vote", @voted && "voted"]}
      phx-click="vote"
      phx-value-id={@song.id}
      aria-pressed={to_string(@voted)}
      aria-label={if @voted, do: "Remove your vote for #{@song.title}", else: "Vote for #{@song.title}"}
      title={if @voted, do: "You voted. Click to undo.", else: "Vote this song up"}
    >
      <span aria-hidden="true">{if @voted, do: "✓", else: "+"}</span>
      <span class="vote-count">{Song.score(@song)}</span>
    </button>
    """
  end

  def score(assigns) do
    ~H"""
    <span class="score" title={voters_title(@song)}>{votes_label(Song.score(@song))}</span>
    """
  end

  def thumb(assigns) do
    ~H"""
    <img :if={@src} class="thumb" src={@src} alt="" loading="lazy" width="80" height="60" />
    <div :if={!@src} class="thumb thumb-empty" aria-hidden="true">♪</div>
    """
  end

  def votes_label(1), do: "1 vote"
  def votes_label(n), do: "#{n} votes"

  def voters_title(song) do
    case Song.voter_names(song) do
      [] -> "No votes yet"
      names -> "Voted by " <> Enum.join(names, ", ")
    end
  end

  def comment_label([]), do: "Comment"
  def comment_label([_]), do: "1 comment"
  def comment_label(comments), do: "#{length(comments)} comments"

  def listening_label([]), do: "No one listening"
  def listening_label([_]), do: "1 listening"
  def listening_label(users), do: "#{length(users)} listening"
end
