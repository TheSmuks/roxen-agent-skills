# Does the skill help?

`verify.sh` checks that the text is true. This checks that an agent writes better modules with
it. The agent gets the task in [`test/eval-task.md`](test/eval-task.md): four modules, without
running anything. [`test/score.pike`](test/score.pike) then runs them in Roxen's own code and makes
32 checks. A module that does not compile loses all of its checks.

## Results of 2026-12-25

Three answers for each row, scored on Roxen 8.3.806. "Old" is both files of the
skill in release 1.4.0, "this skill" is `SKILL.md` alone.

| Model | Without a skill | Old skill | This skill |
|---|---|---|---|
| Haiku | 7, 20, 21 | 25, 27, 27 | 32, 32, 32 |
| Sonnet | 30, 30, 31 | 31, 31, 31 | 32, 32, 32 |

What the answers without this skill got wrong most often:

- The directory listing was empty, because `stat_file()` was missing or did not expect a leading
  slash.
- The filter failed when `result` was -1.
- Tags in the body of a tag were not evaluated: `content_type` had no parser. The old skill said
  that the type decides, and all three Haiku answers with it had this mistake.
- The answer that must show the current time stayed in the RAM cache for 300 seconds.

## Run it

You need a Roxen checkout, a Pike that has `Gz`, and the text of the agent's answer in a file.

```bash
{ cat skills/roxen-modules/SKILL.md; echo ----; cat test/eval-task.md; } \
  | claude -p --model haiku --tools "" --setting-sources "" \
      --system-prompt "You are a coding agent. Answer with the files asked for." > answer.txt

here=$PWD answer=$PWD/answer.txt; cd /path/to/Roxen/server
pike -Metc/modules -Ietc/include -Ibase_server -Pbase_server -P. \
  $here/test/boot.pike $here/test/score.pike $answer
```

Leave out `SKILL.md` for the comparison.

## Limits

- Three answers show large differences only.
- The four modules of the task are close to the four that the skill prints: a location, a tag, a
  filter and a provider. So 32 shows that an agent applies the text to a similar task, not that it
  writes any module right.
- The author of the skill wrote the task too. After reading answers, the author added the check of
  the listing and made the scorer ignore line breaks. All answers were scored again after that.
- The text is given to the agent. This does not show whether an agent loads the skill by itself.
- The modules run without a server: `roxen` and the configuration are stand-ins.
