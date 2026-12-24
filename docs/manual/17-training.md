# 17. Training: looking after a WASP site

For someone who has never used a server. No commands to learn: everything here is done
with the menu. Ten short lessons, each with something to try and a way to check yourself.

**Allow** about two hours, in one go or a lesson a day. **You need** a practice VM (never
practise on a site people use), its address, a user name, a password, and a *key* on your
computer. Whoever runs your server can set that up in half an hour, with chapter 3.

> [!IMPORTANT]
> **To the person setting this up:** take a Proxmox snapshot of the practice VM and call it
> *training-start*. Rolling back to it resets everything for the next learner. Put their SSH
> key on it, and sit with them for lesson 1.

## The colours

The menu and this guide use the same ones.

| Colour | Means | What you do |
|---|---|---|
| <span class="green">● Green</span> | As it should be | Nothing |
| <span class="yellow">▲ Yellow</span> | Works, but worth a look | This week |
| <span class="red">✗ Red</span> | Needs you | Now. It says where to go |
| <span class="blue">1 2 3 Blue</span> | What you can type | Type it, then press Enter |
| <span class="grey">Grey</span> | Detail for the curious | Skip it |

The signs ●, ▲ and ✗ say the same without colour.

## Words you will meet

| Word | In plain language |
|---|---|
| **Server** | A computer that is always on and has no screen of its own |
| **VM** | A computer made of software, living inside a bigger one. Yours holds one website |
| **Proxmox** | The program on the bigger computer that runs the VMs |
| **WordPress** | The program that makes the website |
| **wp-admin** | The part of WordPress where you write pages. You open it in your browser |
| **Plugin** | An add-on for WordPress: a contact form, a shop |
| **Database** | Where WordPress keeps text, users and orders. Pictures are not in it |
| **Backup** | A copy to go back to |
| **Snapshot** | A photograph of the whole VM, taken in Proxmox in seconds. For undoing today's change, not for keeping |
| **Two-factor** | A password, plus a code from your phone. A stolen password alone is then useless |
| **Reverse proxy** | The doorman: visitors reach it first, and it passes them to the right VM |
| **IP address** | A computer's number on the network, like 203.0.113.7 |
| **403** | "I know what you want and you may not have it" |
| **CrowdSec** | The part that notices attackers and shuts them out |

## Lesson 1. Getting in and out

*10 minutes. You learn: to open the menu, and to leave.*

**On Windows** open *Terminal*. **On a Mac** open *Terminal*, from Applications,
Utilities. Type this with your own user name and address, then press Enter:

```sh
ssh <your-user>@<address>
```

1. The first time, it asks whether you trust this computer. Compare the letters it shows
   with those you were given, then type `yes`.
2. It lets you in with the key on your computer. That key is why it does not ask for the
   VM's password: a password can be guessed, a key cannot. If the key itself has a
   password, you are asked for that.
3. Now open the menu. This does ask for your password on the VM. **Nothing appears as you
   type, not even dots.** That is normal. Type it and press Enter:

```sh
doas wasp-menu
```

To leave: `q` and Enter closes the menu, then `exit` and Enter closes the connection.

> [!NOTE]
> **"Permission denied (publickey)"** means this computer has no key for that VM. Ask, or
> use the other way in: in Proxmox, click the VM, then *Console*, and sign in with your user
> name and password. The same menu opens there, but you cannot paste into it.

> [!TIP]
> **Try it.** Open the menu, leave it, and close the connection. Do it twice without
> looking at this page.

## Lesson 2. Reading the first screen

*5 minutes. You learn: to know in three seconds whether anything needs you.*

![The first screen: four green lights, All is well, and eight numbered choices](../assets/screens/home.svg)

Read the lights from the top. If the last line says <span class="green">All is
well</span>, you may stop there. Here is one that is not:

![The same screen with two red lights: the last backup is four days old and the disk is 91 percent full](../assets/screens/home-trouble.svg)

Two things are wrong, and visitors cannot see either of them yet. That is what the lights
are for. The backup line says where to go: <span class="blue">3</span>. A disk that is
nearly full is for whoever runs your server, today.

Three keys work everywhere: a number does something, <span class="blue">b</span> goes
back, <span class="blue">?</span> explains.

> [!TIP]
> **Check yourself.** The screen shows ▲ Site, *showing the maintenance page*. Is the site
> broken?
> *No. Somebody closed it on purpose. Ask who, before you open it.*

## Lesson 3. Checking the site

*10 minutes. You learn: to run a check and understand the answer.*

Choose <span class="blue">1</span>, *Check my site*, then <span class="blue">1</span>,
*A quick look*.

![A quick look: the command in grey, its answer, and in green: What this means, everything that was checked is as it should be](../assets/screens/result.svg)

Every result has the same three parts:

1. **What is about to run**, in grey. Skip it.
2. **The answer**, between the two lines of dashes. This can be long.
3. **What this means.** Read this first.

Now try <span class="blue">2</span>, *A full check*. It prints a page or two. Do not read
it all: look for <span class="yellow">!</span> and <span class="red">✗</span>. The line
under each says how to put it right.

> [!TIP]
> **Try it.** On the practice VM a full check nearly always has a yellow line about email,
> because it has none. Find it. Is it urgent?
> *Not on a practice VM. On a real site, yes: nobody would be warned of anything.*

## Lesson 4. Helping someone sign in

*20 minutes. You learn: the four usual problems, and the one thing to do before any of them.*

> [!CAUTION]
> **Ring them back.** The easiest way into a website is to phone someone helpful and say
> "I've lost my password". Before you change anything for anybody, call them on a number
> you already had. Not the one in the email. Every time, even when it is awkward, and
> most of all when it is urgent.

![Help someone sign in: seven choices, each named after what the person says](../assets/screens/people.svg)

| They say | You choose | What happens |
|---|---|---|
| "I forgot my password" | <span class="blue">2</span> | You get a link that works once. Send it to them directly |
| "It says too many attempts" | <span class="blue">3</span> | They may try again at once. The password stays the same |
| "I have a new phone" | <span class="blue">4</span> | Their old codes stop working, and they set up new ones |
| "It says I should have set up two-factor" | <span class="blue">5</span> | They get the same number of days again |

You never see or choose anyone's password. If someone asks you for theirs, the answer is
a link.

> [!TIP]
> **Try it.** Use <span class="blue">6</span> to make an account called `learner` who may
> *look after all pages*. Then pretend they forgot their password and make a link. Then
> choose <span class="blue">1</span>: is `learner` in the list?
> *No. That list is administrators only. Learner is an editor.*

> [!TIP]
> **Check yourself.** An email from the owner says: "I'm travelling and locked out, my
> phone was stolen, please remove the two-factor, it's urgent." What do you do?
> *Ring the owner on the number you have. If you cannot reach them, do nothing. A real
> owner will understand. Everything about that message is what an attacker would write.*

## Lesson 5. Backups

*15 minutes. You learn: to make one, to prove it works, and what it does not contain.*

![Backups: make one now, prove the last one works, is a copy kept somewhere else, and more](../assets/screens/backups.svg)

1. Choose <span class="blue">1</span>, *Make one now*. A few seconds.
2. Choose <span class="blue">2</span>, *Prove the last one works*. This builds a second,
   hidden database from the copy, looks inside, and throws it away. The live site is not
   touched.
3. Choose <span class="blue">3</span>, *Is a copy kept somewhere else?*

> [!WARNING]
> **This backup has no pictures and no plugins.** It holds the words, the users and the
> orders. The copy that has everything is the one Proxmox makes of the whole VM. A site
> needs both. If number 3 shows no copy elsewhere, tell whoever runs your server.

**Before anything risky, take a snapshot too.** In Proxmox: click the VM, *Snapshots*,
*Take Snapshot*, give it a name with the date. If it goes wrong, the same page has
*Rollback*. Delete it after a few days: it is not a backup, and it grows.

> [!TIP]
> **Check yourself.** A colleague deleted a page this morning. The backup ran at two in the
> night. Can you get it back?
> *Yes, but look in wp-admin first: Pages, Bin keeps deleted pages for thirty days.
> Going back to a backup loses everything written since.*

## Lesson 6. Updating

*20 minutes. You learn: the order, and why an update is never "just a click".*

Most websites that are broken into had an old plugin. Updating is the most useful thing
you will do here. Choose <span class="blue">4</span> and go down the list:

1. **See what is waiting.**
2. **Make a backup.** And a snapshot, as in lesson 5.
3. **Plugins and themes.**
4. **WordPress.** The new one is started beside the site and tested. Only if it works does
   it take over, so visitors notice a few seconds at most.
5. **WASP itself.**

Before anything changes you get this question:

![The question before a change: This changes something. Type yes to go ahead, or Enter to leave it](../assets/screens/asks.svg)

<span class="red">Red, with [!]</span> means something will change. Type the whole word
`yes`. **Pressing Enter always leaves things as they are**, so if you are not sure, press
Enter.

Afterwards open the site, as a visitor would. Look at the front page, one other page, the
contact form, and anything that takes money. A check cannot tell that a button moved.

> [!TIP]
> **Try it.** Update the plugins on the practice VM. When it asks, press Enter first and
> see that nothing happens. Then do it again and type `yes`.

> [!TIP]
> **Check yourself.** It is Friday, four o'clock. Eleven plugins are waiting. Now?
> *Monday, unless one of them is a security fix. An update is only done when somebody has
> time to look at the site afterwards.*

## Lesson 7. When something is wrong

*20 minutes. You learn: to stay calm and choose what you see.*

![Something is wrong: nine choices, each a thing you might see](../assets/screens/wrong.svg)

**Choose what you see, not what you think caused it.** WASP looks, and then says what it
found. First answer three questions, because they decide everything:

1. **Is it only you?** Try your phone, with wifi off.
2. **What changed last?** An update, a new plugin, a new person?
3. **Since when?**

> [!TIP]
> **Try it: make a fault and find it.** Choose <span class="blue">7</span> on the first
> screen, *Change the website*, then <span class="blue">1</span>, and let it say "Back at
> noon". Open the site in a private browser window. Now go to the first screen: which
> light changed? Open the site again with <span class="blue">2</span>.

Two things people meet in their first week that are **not** faults:

- **"I can't install a plugin in wp-admin."** On purpose. Somebody who steals a password
  cannot add one either. Install it from the menu: <span class="blue">7</span>, then
  <span class="blue">5</span>.
- **"wp-admin says 403."** Usually on purpose too. It opens only from certain addresses,
  and yours has changed. Choose <span class="blue">5</span>, then
  <span class="blue">3</span>.

## Lesson 8. Is it safe?

*15 minutes. You learn: to ask the four questions, and what to do on a bad day.*

![Is my site safe: is there anything harmful in it, does a plugin have a known flaw, are attackers being blocked, could a hacked plugin send data out](../assets/screens/safe.svg)

Three of these try the bad thing and see whether it is stopped. The first one looks
through every file. What it finds comes in two strengths:

- <span class="yellow">High</span>: unusual. Often there is an ordinary reason. An
  administrator you added yourself is reported here for a while. Ask before acting.
- <span class="red">Critical</span>: hardly ever innocent.

> [!CAUTION]
> **If you think the site was hacked, in this order:**
> 1. **Delete nothing.** The bad file shows how they got in.
> 2. **Snapshot** in Proxmox. Call it *evidence* and the date.
> 3. **Tell** the person responsible for the server. By phone, not by email from the site.
> 4. If visitors could be harmed, close the site: <span class="blue">7</span>, then
>    <span class="blue">1</span>.
> 5. Then chapter 15, together.
>
> You are not in trouble for raising it and being wrong.

> [!TIP]
> **Check yourself.** An email arrives: "WASP alert: your site is infected, sign in here to
> clean it", with a button. Real?
> *No. WASP's emails are plain text, with no button, and never ask for a password. Open
> the menu yourself and look.*

## Lesson 9. Changing the website

*10 minutes. You learn: which changes are made where.*

| To change | Go to |
|---|---|
| Words, pictures, menus, a new page | wp-admin, in your browser |
| A plugin | The menu, <span class="blue">7</span>, then <span class="blue">5</span> |
| Comments on or off, visitor statistics | The menu, <span class="blue">7</span>, then <span class="blue">3</span> |
| What Google shows | The page's own *Search & sharing* box in wp-admin; the business details in the menu, <span class="blue">7</span>, then <span class="blue">4</span> |
| The site's look | Your theme, in wp-admin. After a snapshot |

Before a new plugin, three questions. Is it on wordpress.org? Was it updated this year?
Do we really need it? Each one is another door to look after.

> [!TIP]
> **Try it.** Cannot find something? Press <span class="blue">f</span> on the first screen
> and type a word.
>
> ![Find: typing the word password lists the two tools about passwords](../assets/screens/find.svg)

## Lesson 10. Connections and keys

*10 minutes. You learn: what a key is and how to handle one.*

![Connections: email, warnings, Wordfence, CrowdSec, backups elsewhere and WASP Hive, each connected or not](../assets/screens/connections.svg)

A **key** (or *token*, or *app password*) is a password for a machine. It lets this VM use
one service, for one purpose, and can be cancelled without changing yours.

- **Make a separate one** for each site, and name it after the site.
- **Paste it only into the menu.** It does not show as you paste. That is normal.
- **Never put one in an email or a chat.** If it happens, it is not a disaster: cancel it
  at the service and make a new one.

The first two connections matter on every site. Without <span class="blue">1</span> the
site cannot send mail, so <span class="blue">2</span> can warn nobody.

> [!TIP]
> **Try it.** Ask for a test mail account, connect it with <span class="blue">1</span>, and
> send a test. Then look in the inbox, and in the junk folder. "Sent" on the screen only
> means it left.

## The monthly half hour

Copy this into your calendar.

- [ ] First screen: are all the lights green?
- [ ] <span class="blue">3</span>, <span class="blue">2</span>: prove the last backup works
- [ ] Take a snapshot in Proxmox
- [ ] <span class="blue">4</span>: see what is waiting, then update in order
- [ ] Open the site: front page, one other page, the form. Did the form's mail arrive?
- [ ] <span class="blue">6</span>, <span class="blue">1</span> and <span class="blue">2</span>: anything harmful? A plugin with a flaw?
- [ ] <span class="blue">2</span>, <span class="blue">1</span>: does everyone on the list still work here?
- [ ] Delete last month's snapshot

The last question about people finds more than any scanner.

## Stop and ask when

- a line says **Critical**, or you find an administrator nobody knows
- the disk is above 90%
- you are about to go back to an earlier copy
- the same thing has failed twice. A third try rarely helps and often hides the cause
- somebody is hurrying you

Asking early is part of the job. Send what helps: what you saw, when it began, what
changed last, and the report from <span class="blue">1</span>, <span class="blue">4</span>.
It leaves passwords out. Still, read it before you send it.

## Final exercise

On the practice VM, without looking back. Forty minutes.

1. Say whether the site is well, and how you know.
2. Make a backup and prove it.
3. A new colleague, Sam, will write articles. Give them the smallest account that works.
4. Install the plugin *Contact Form 7*.
5. Close the site with the message "Back at three", check it as a visitor, open it again.
6. Find out whether attackers are being blocked.
7. Make a report. Where did it put it?

<details>
<summary>Answers</summary>

1. The lights, then <span class="blue">1</span>, <span class="blue">1</span>. Best of all, open it in a browser.
2. <span class="blue">3</span>, then <span class="blue">1</span> and <span class="blue">2</span>.
3. <span class="blue">2</span>, <span class="blue">6</span>, and choice 1: write and publish their own pages. Not administrator.
4. <span class="blue">7</span>, <span class="blue">5</span>, and the name `contact-form-7`.
5. <span class="blue">7</span>, <span class="blue">1</span>. A private window, because you, signed in, still see the site. Then <span class="blue">2</span>.
6. <span class="blue">6</span>, <span class="blue">3</span>.
7. <span class="blue">1</span>, <span class="blue">4</span>. It prints the file's name at the end.

</details>

**Done?** Roll the practice VM back to *training-start* for the next person. You are ready
for a real site, with someone beside you the first month.
