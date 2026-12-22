defmodule MusicVoter.YouTubeTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import Mox

  alias MusicVoter.YouTube
  alias MusicVoter.HTTPClientMock

  setup :verify_on_exit!

  @items [
    %{
      "id" => %{"kind" => "youtube#video", "videoId" => "LPTlvQ1Zet0"},
      "kind" => "youtube#searchResult",
      "snippet" => %{
        "title" => "Ric Flair Drip (Official Music Video)",
        "channelTitle" => "21SavageVEVO",
        "thumbnails" => %{
          "default" => %{"url" => "https://i.ytimg.com/vi/LPTlvQ1Zet0/default.jpg"}
        }
      }
    },
    %{
      "id" => %{"kind" => "youtube#video", "videoId" => "UkoUJZ-uR6Y"},
      "kind" => "youtube#searchResult",
      "snippet" => %{"title" => "Beautiful To Me &amp; You (Audio)"}
    }
  ]

  defp respond(status, body) do
    expect(HTTPClientMock, :get!, fn _url -> %{status_code: status, body: body} end)
  end

  describe "search/1" do
    test "returns normalized results from a successful response" do
      respond(200, Jason.encode!(%{"items" => @items}))

      assert {:ok, [first, second]} = YouTube.search("ric flair")

      assert first == %{
               vid: "LPTlvQ1Zet0",
               title: "Ric Flair Drip (Official Music Video)",
               channel: "21SavageVEVO",
               thumbnail: "https://i.ytimg.com/vi/LPTlvQ1Zet0/default.jpg"
             }

      assert second.title == "Beautiful To Me & You (Audio)"
      assert second.channel == nil
      assert second.thumbnail == nil
    end

    test "skips items that aren't playable videos instead of failing the search" do
      items = [
        %{"id" => %{"kind" => "youtube#channel", "channelId" => "UC123"}, "snippet" => %{}},
        %{"id" => "not-a-map"},
        %{"kind" => "youtube#searchResult"},
        %{"id" => %{"kind" => "youtube#video", "videoId" => "abc123"}}
        | @items
      ]

      respond(200, Jason.encode!(%{"items" => items}))

      log =
        capture_log(fn ->
          assert {:ok, results} = YouTube.search("mixed")
          assert Enum.map(results, & &1.vid) == ["abc123", "LPTlvQ1Zet0", "UkoUJZ-uR6Y"]
          assert hd(results).title == "Untitled video"
        end)

      assert log =~ "Skipping YouTube search item"
      assert log =~ "youtube#channel"
    end

    test "returns an empty list when the API has no results" do
      respond(200, Jason.encode!(%{"items" => []}))
      assert YouTube.search("zzzzzzzz") == {:ok, []}
    end

    test "calls the YouTube v3 search endpoint with a URL-encoded query" do
      expect(HTTPClientMock, :get!, fn url ->
        assert url =~ "https://www.googleapis.com/youtube/v3/search?"
        assert url =~ "part=snippet"
        assert url =~ "maxResults=5"
        assert url =~ "type=video"
        assert url =~ "q=ric%20flair%20drip"
        %{status_code: 200, body: Jason.encode!(%{"items" => []})}
      end)

      YouTube.search("ric flair drip")
    end

    test "includes the API key from YOUTUBE_API_KEY" do
      original = System.get_env("YOUTUBE_API_KEY")
      System.put_env("YOUTUBE_API_KEY", "test-key-123")

      on_exit(fn ->
        if original,
          do: System.put_env("YOUTUBE_API_KEY", original),
          else: System.delete_env("YOUTUBE_API_KEY")
      end)

      expect(HTTPClientMock, :get!, fn url ->
        assert url =~ "key=test-key-123"
        %{status_code: 200, body: Jason.encode!(%{"items" => []})}
      end)

      YouTube.search("anything")
    end

    test "returns {:error, :quota} and logs when the API quota is reached (403)" do
      respond(403, Jason.encode!(%{"error" => %{"code" => 403}}))

      log = capture_log(fn -> assert YouTube.search("quota") == {:error, :quota} end)

      assert log =~ "API quota reached"
    end

    test "returns {:error, :unavailable} for other error statuses" do
      respond(500, "oops")

      capture_log(fn -> assert YouTube.search("boom") == {:error, :unavailable} end)
    end

    test "returns {:error, :unavailable} when the body is not valid JSON" do
      respond(200, "<html>not json</html>")

      capture_log(fn -> assert YouTube.search("bad body") == {:error, :unavailable} end)
    end

    test "returns {:error, :unavailable} when the HTTP client raises" do
      expect(HTTPClientMock, :get!, fn _url -> raise HTTPoison.Error, reason: :timeout end)

      log = capture_log(fn -> assert YouTube.search("timeout") == {:error, :unavailable} end)
      assert log =~ "timeout"
    end
  end
end
