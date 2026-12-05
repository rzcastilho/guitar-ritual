# 001-mvp / 004 — Video clips in the exercise

**Source:** [§ FR-4 Exercise editor: video clips](../../guitar-ritual/03-functional-requirements.md#fr-4-exercise-editor-video-clips), [§ INT-2 Video platform](../../guitar-ritual/05-integrations.md#int-2-video-platform), [§ DM-3 Video clip](../../guitar-ritual/04-data-model.md#dm-3-video-clip), [§ 2 Exercises](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercises)

**Prerequisites:** 001-mvp/003-exercise-library.

## Prompt

> People who study from video lessons waste time hunting for the right point in the video for every exercise. Here the guitarist stores, inside the exercise, the exact interval that matters. In the editor, they paste a YouTube video link, enter start and end as minutes and seconds (for example 2:15; an empty start means zero) and, optionally, a name for the clip; a clip without a name gets a numbered default name ("Clip 1", "Clip 2"). An exercise can have several clips, from the same video or different videos. Each clip appears in the list with the video thumbnail, name, interval and duration, and has a "Loop clip" option that decides whether playback jumps back to the start on reaching the end. The user removes clips from the list. The exercise summary and the library now count the videos.
>
> The product stores only the video identifier, start, end, name and the loop option; it never stores or redistributes the video. The platform constraint is fixed: videos come from YouTube and play in an embedded player under the platform's terms.
>
> Scenarios: when the link is not recognized as a YouTube video, the form shows "link not recognized" and adds nothing. When a time is "2:7x", it shows that the expected format is minutes:seconds. When the end (1:00) does not come after the start (1:30), it refuses with a specific message. When the link is valid but the video is private, removed or has embedding blocked, the clip is accepted and marked unavailable, with options to open it on the platform and to remove it.

## Scope boundary

Does not include playing the clip (editor preview and session player are in 001-mvp/007-clip-player).
