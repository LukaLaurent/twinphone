using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Text;
using System.Windows.Forms;

namespace Twinphone
{
    internal sealed partial class MainForm
    {
        private static int group;
        private Label createHint;
        private TextField createName;
        private Segmented createVersion, createPower, createStorage;
        private Toggle createPlay, createAccept;
        private PillButton createButton;
        private VirtualPhone editing;
        private static readonly Dictionary<string, long> sizes = new Dictionary<string, long>();
        private static readonly int[] Ram = { 2048, 3072, 4096 };
        private static readonly int[] StorageSizes = { 8, 16, 32 };

        public static int Group { set { group = value; } }

        private bool ShowSteps { get { return Program.Demo ? DevTools.Steps : !app.Cfg.SetupDone; } }

        private static int CoresFor(int power)
        {
            int cpus = Math.Max(2, Environment.ProcessorCount);
            return power == 0 ? 2 : Math.Min(power == 1 ? 4 : 6, cpus);
        }

        private string Signature()
        {
            StringBuilder sb = new StringBuilder();
            sb.Append(app.Dm.Checked).Append(app.FirewallReady).Append(app.VirtProblem).Append(app.StorageProgress >= 0).Append(L.Lang).Append(app.Cfg.SetupDone).Append(app.Cfg.Port);
            SetupJob job = app.Job;
            sb.Append(job == null ? "-" : job.Phase == JobPhase.Failed ? "failed" : "job").Append(Phones.All().Count);
            if (tab == 1) return sb.ToString();
            sb.Append(app.Br.PairCode);
            foreach (VirtualPhone v in app.Dm.Snapshot())
                sb.Append('|').Append(v.Id).Append(v.Name).Append(v.State).Append(v.InUse).Append(v.Pending).Append(v.Error);
            foreach (Session s in app.Br.Sessions()) sb.Append('#').Append(s.Sid);
            return sb.ToString();
        }

        private VirtualPhone FirstPhone()
        {
            VirtualPhone other = null;
            foreach (VirtualPhone v in app.Dm.Snapshot())
            {
                if (v.Pending) continue;
                if (v.Avd != null) return v;
                other = v;
            }
            return other;
        }

        private void BuildSteps()
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad;
            SetupJob job = app.Job;
            VirtualPhone phone = FirstPhone();
            bool first = phone != null, paired = Program.Demo ? DevTools.Paired : Phones.All().Count > 0, all = first && paired;

            Label title = Ui.Text(L.T(all ? "stepsDone" : "stepsTitle"), Fonts.Head(21f * sc), p.Text, p.Bg);
            title.Location = new Point(pad + D(2), D(20));
            content.Controls.Add(title);
            Label sub = Ui.Text(all ? L.F("hintReady", Bridge.PcName) : L.T("stepsHint"), Fonts.Body(14f * sc), p.Muted, p.Bg);
            sub.MaximumSize = new Size(cw - D(4), 0);
            sub.Location = new Point(pad + D(3), title.Top + title.PreferredHeight + D(4));
            content.Controls.Add(sub);

            int h1 = D(job != null ? 128 : 96), h2 = D(96), h3 = D(paired ? 96 : app.FirewallReady ? 120 : 166);
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, sub.Top + sub.PreferredHeight + D(18), cw, h1 + h2 + h3);
            card.Dividers.Add(h1);
            card.Dividers.Add(h1 + h2);
            content.Controls.Add(card);

            string virt = first || job != null ? null : app.VirtProblem;
            if (job != null) BuildJob(card, job, h1);
            else
            {
                string hint = first ? phone.Name + ", " + DetailText(phone) : virt != null ? L.T(virt == "arm" ? "virtArm" : "virtOff") : L.T("step1Hint");
                PillButton go = null;
                if (virt == "off") go = new PillButton(sc, L.T("showMe"), true, delegate { ShowVirtHelp(); });
                else if (!first && virt == null) go = new PillButton(sc, L.T("choose"), true, delegate { SelectTab(PageCreate); });
                Label d = Step(card, 0, h1, 1, first, !first, L.T("step1"), hint, go);
                if (first) rowDetails["step"] = d;
            }

            bool second = (first || job != null && job.Phase != JobPhase.Failed) && !paired;
            Step(card, h1, h2, 2, paired, second, L.T("step2"), L.T("step2Hint"),
                paired ? null : new PillButton(sc, L.T("showCode"), second, delegate { SelectTab(PagePhone); }));

            int y = h1 + h2;
            if (paired) Step(card, y, h3, 3, true, false, L.T("step3"), L.F("step3Done", PairedNames()), null);
            else
            {
                StepDot dot = new StepDot(sc, 3, false, false);
                dot.Location = new Point(D(20), y + D(20));
                card.Controls.Add(dot);
                string code = app.Br.PairCode;
                Label c = Ui.Text(code.Substring(0, 3) + " " + code.Substring(3), Fonts.Head(26f * sc), p.Text, p.Surface);
                c.Location = new Point(cw - D(18) - c.PreferredWidth, y + D(16));
                card.Controls.Add(c);
                Label t = Ui.Text(L.T("step3"), Fonts.Strong(15f * sc), p.Text, p.Surface);
                t.Location = new Point(D(72), y + D(18));
                card.Controls.Add(t);
                List<string> ips = Bridge.Addresses();
                Label hint = Ui.Text(app.Br.ListenError != null ? L.F("hintPortBusy", app.Cfg.Port) : L.F("step3Hint", Bridge.PcName) + "\n" + (ips.Count > 0 ? L.F("thisPc", ips[0]) : L.T("noNetwork")), Fonts.Body(13f * sc), app.Br.ListenError != null ? p.Danger : p.Muted, p.Surface);
                hint.MaximumSize = new Size(c.Left - D(84), 0);
                hint.Location = new Point(D(72), t.Top + t.PreferredHeight + D(4));
                card.Controls.Add(hint);
                if (!app.FirewallReady)
                {
                    PillButton fw = new PillButton(sc, L.T("firewall"), false, delegate { app.AllowFirewall(); }, 34);
                    fw.Location = new Point(D(72), y + h3 - fw.Height - D(16));
                    card.Controls.Add(fw);
                }
            }

            PillButton end = all ? new PillButton(sc, L.T("done"), true, delegate { app.FinishSetup(); }) : new PillButton(sc, L.T("skip"), false, delegate { app.FinishSetup(); });
            end.Location = new Point(pad + cw - end.Width, card.Bottom + D(18));
            content.Controls.Add(end);
        }

        private static string PairedNames()
        {
            if (Program.Demo) return "Pixel 9";
            List<string> names = new List<string>();
            foreach (PairedPhone x in Phones.All()) names.Add(x.Name);
            return string.Join(", ", names.ToArray());
        }

        private Label Step(Card card, int y, int h, int number, bool done, bool current, string title, string hint, PillButton button)
        {
            Palette p = Theme.P;
            StepDot dot = new StepDot(sc, number, done, current);
            dot.Location = new Point(D(20), y + (h - dot.Height) / 2);
            card.Controls.Add(dot);
            int right = card.Width - D(20);
            if (button != null)
            {
                button.Location = new Point(right - button.Width, y + (h - button.Height) / 2);
                card.Controls.Add(button);
                right = button.Left - D(14);
            }
            Label t = Ui.Text(title, Fonts.Strong(15f * sc), p.Text, p.Surface);
            Label d = Ui.Text(hint, Fonts.Body(13f * sc), p.Muted, p.Surface);
            t.MaximumSize = d.MaximumSize = new Size(right - D(72), 0);
            int block = t.PreferredHeight + D(4) + d.PreferredHeight;
            t.Location = new Point(D(72), y + (h - block) / 2);
            d.Location = new Point(D(72), t.Top + t.PreferredHeight + D(4));
            card.Controls.Add(t);
            card.Controls.Add(d);
            return d;
        }

        private void BuildJob(Card card, SetupJob job, int h)
        {
            Palette p = Theme.P;
            bool failed = job.Phase == JobPhase.Failed;
            StepDot dot = new StepDot(sc, 1, false, true);
            dot.Location = new Point(D(20), D(20));
            card.Controls.Add(dot);
            PillButton cancel = new PillButton(sc, L.T("cancel"), false, delegate { app.CancelJob(); }, 34);
            cancel.Location = new Point(card.Width - D(20) - cancel.Width, D(18));
            card.Controls.Add(cancel);
            int right = cancel.Left;
            if (failed)
            {
                PillButton retry = new PillButton(sc, L.T("retry"), true, delegate { app.RetryJob(); }, 34);
                retry.Location = new Point(cancel.Left - D(8) - retry.Width, D(18));
                card.Controls.Add(retry);
                right = retry.Left;
            }
            jobTitle = Ui.Text(job.Title, Fonts.Strong(15f * sc), p.Text, p.Surface);
            jobTitle.AutoSize = false;
            jobTitle.AutoEllipsis = true;
            jobTitle.Bounds = new Rectangle(D(72), D(24), right - D(84), jobTitle.PreferredHeight);
            card.Controls.Add(jobTitle);
            jobDetail = Ui.Text(job.Detail, Fonts.Body(13f * sc), failed ? p.Danger : p.Muted, p.Surface);
            jobDetail.AutoSize = false;
            jobDetail.Bounds = new Rectangle(D(72), D(failed ? 60 : 56), card.Width - D(92), D(failed ? 56 : 22));
            card.Controls.Add(jobDetail);
            if (failed) return;
            jobBar = new ProgressLine(sc, card.Width - D(92));
            jobBar.Location = new Point(D(72), D(90));
            jobBar.Value = job.Progress;
            card.Controls.Add(jobBar);
        }

        private void ShowVirtHelp()
        {
            using (TextDialog d = new TextDialog(L.T("virtTitle"), L.T("virtOff"), L.T("virtSteps"), 170, L.T("virtOpen"), delegate { Program.OpenPath(Path.Combine(Environment.SystemDirectory, "OptionalFeatures.exe")); }))
                d.ShowDialog(this);
        }

        private void BuildHome()
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad;

            Card status = new Card(sc);
            status.Bounds = new Rectangle(pad, pad, cw, D(104));
            glyph = new Glyph(sc, 56, app.CurrentMark);
            glyph.Location = new Point(D(22), (status.Height - glyph.Height) / 2);
            statusTitle = Ui.Text("", Fonts.Head(18.5f * sc), p.Text, p.Surface);
            statusTitle.Location = new Point(D(96), D(24));
            statusTitle.MaximumSize = new Size(cw - D(116), 0);
            statusHint = Ui.Text("", Fonts.Body(13.5f * sc), p.Muted, p.Surface);
            statusHint.Location = new Point(D(96), D(56));
            statusHint.MaximumSize = new Size(cw - D(116), 0);
            status.Controls.Add(glyph);
            status.Controls.Add(statusTitle);
            status.Controls.Add(statusHint);
            content.Controls.Add(status);

            Card pair = new Card(sc);
            pair.Bounds = new Rectangle(pad, status.Bottom + D(14), cw, D(app.FirewallReady ? 108 : 152));
            if (app.Cfg.AllowPairing)
            {
                Label pl = Ui.Text(L.T("pairCode"), Fonts.Body(13f * sc), p.Muted, p.Surface);
                pl.Location = new Point(D(20), D(16));
                pair.Controls.Add(pl);
                string code = app.Br.PairCode;
                Label pc = Ui.Text(code.Substring(0, 3) + " " + code.Substring(3), Fonts.Head(24f * sc), p.Text, p.Surface);
                pc.Location = new Point(D(18), D(36));
                pair.Controls.Add(pc);
            }
            else
            {
                Label off = Ui.Text(L.T("pairOff"), Fonts.Strong(14.5f * sc), p.Text, p.Surface);
                off.Location = new Point(D(20), D(34));
                pair.Controls.Add(off);
            }
            PillButton getApp = new PillButton(sc, L.T("phoneApp"), false, delegate { SelectTab(PagePhone); }, 34);
            getApp.Location = new Point(pair.Width - D(20) - getApp.Width, D(18));
            pair.Controls.Add(getApp);
            if (app.Cfg.AllowPairing)
            {
                PillButton newCode = new PillButton(sc, L.T("newCode"), false, delegate { app.Br.NewCode(); }, 34);
                newCode.Location = new Point(getApp.Left - D(8) - newCode.Width, getApp.Top);
                pair.Controls.Add(newCode);
            }
            List<string> ips = Bridge.Addresses();
            Label ip = Ui.Text(ips.Count > 0 ? L.F("thisPc", string.Join(", ", ips.ToArray())) : L.T("noNetwork"), Fonts.Body(13f * sc), p.Muted, p.Surface);
            ip.AutoSize = false;
            ip.AutoEllipsis = true;
            ip.Bounds = new Rectangle(D(20), D(74), pair.Width - D(40), ip.PreferredHeight);
            pair.Controls.Add(ip);
            if (!app.FirewallReady)
            {
                PillButton fw = new PillButton(sc, L.T("firewall"), true, delegate { app.AllowFirewall(); }, 34);
                fw.Location = new Point(D(20), D(102));
                pair.Controls.Add(fw);
            }
            content.Controls.Add(pair);

            int top = pair.Bottom + D(20);
            Label head = Ui.Text(L.T("phones"), Fonts.Head(16f * sc), p.Text, p.Bg);
            PillButton add = new PillButton(sc, L.T("new"), app.FirewallReady, delegate { if (app.VirtProblem == "off") ShowVirtHelp(); SelectTab(PageCreate); }, 34);
            add.Enabled = app.Job == null && app.StorageProgress < 0 && app.VirtProblem != "arm";
            add.Location = new Point(pad + cw - add.Width, top);
            head.Location = new Point(pad + D(2), top + (add.Height - head.PreferredHeight) / 2);
            content.Controls.Add(head);
            content.Controls.Add(add);

            Card list = new Card(sc);
            list.Bounds = new Rectangle(pad, add.Bottom + D(12), cw, content.Height - add.Bottom - D(12) - pad);
            content.Controls.Add(list);
            List<VirtualPhone> phones = app.Dm.Snapshot();
            if (phones.Count == 0)
            {
                NovaBox nova = new NovaBox(sc, 52);
                Label e = Ui.Centered(L.T("empty"), Fonts.Body(14f * sc), p.Muted, p.Surface, list.Width - D(8), 0);
                int block = nova.Height + D(12) + e.Height;
                nova.Location = new Point((list.Width - nova.Width) / 2, (list.Height - block) / 2);
                e.Location = new Point(D(4), nova.Bottom + D(12));
                list.Controls.Add(nova);
                list.Controls.Add(e);
                return;
            }
            Pane host = new Pane();
            host.BackColor = p.Surface;
            host.Bounds = new Rectangle(D(5), D(5), list.Width - D(10), list.Height - D(10));
            host.AutoScroll = true;
            host.HandleCreated += delegate { if (p.Dark) Frame.DarkScroll(host.Handle); };
            list.Controls.Add(host);
            int rowH = D(66), y = 0;
            int inner = phones.Count * rowH > host.Height ? host.Width - SystemInformation.VerticalScrollBarWidth : host.Width;
            for (int i = 0; i < phones.Count; i++)
            {
                AddPhoneRow(host, phones[i], y, inner, rowH, i > 0);
                y += rowH;
            }
        }

        private void AddPhoneRow(Pane host, VirtualPhone v, int y, int width, int h, bool divider)
        {
            Palette p = Theme.P;
            Pane row = new Pane();
            row.BackColor = p.Surface;
            row.Bounds = new Rectangle(0, y, width, h);
            if (divider)
                row.Paint += delegate(object s, PaintEventArgs e)
                {
                    using (Pen pen = new Pen(p.Border, Math.Max(1f, (float)Math.Floor(sc))))
                        e.Graphics.DrawLine(pen, D(18), 0, row.Width - D(18), 0);
                };
            host.Controls.Add(row);

            Mark mk = v.InUse ? Mark.Live : v.State == DevState.On ? Mark.Ready : Mark.Off;
            Glyph g = new Glyph(sc, 40, mk);
            g.Location = new Point(D(16), (h - g.Height) / 2);
            row.Controls.Add(g);

            int right = width - D(14);
            SetupJob job = v.Pending ? app.Job : null;
            bool failed = job != null && job.Phase == JobPhase.Failed;
            if (job != null)
            {
                PillButton cancel = new PillButton(sc, L.T("cancel"), false, delegate { app.CancelJob(); }, 34);
                cancel.Location = new Point(right - cancel.Width, (h - cancel.Height) / 2);
                row.Controls.Add(cancel);
                right = cancel.Left - D(10);
                if (failed)
                {
                    PillButton retry = new PillButton(sc, L.T("retry"), false, delegate { app.RetryJob(); }, 34);
                    retry.Location = new Point(cancel.Left - D(8) - retry.Width, cancel.Top);
                    row.Controls.Add(retry);
                    right = retry.Left - D(10);
                }
            }
            else if (!v.External && !v.Pending)
            {
                MoreButton more = new MoreButton(sc);
                more.Location = new Point(right - more.Width, (h - more.Height) / 2);
                more.Click += delegate { ShowRowMenu(v, more); };
                row.Controls.Add(more);
                right = more.Left - D(6);
                bool on = v.State == DevState.On || v.State == DevState.Starting;
                PillButton act = new PillButton(sc, on ? L.T("stop") : L.T("start"), false, delegate
                {
                    if (v.State == DevState.Off) app.Dm.StartAsync(v);
                    else if (v.State == DevState.On || v.State == DevState.Starting) app.Dm.StopAsync(v);
                }, 34);
                act.Enabled = app.Dm.Checked && app.StorageProgress < 0 && (v.State == DevState.Off || v.State == DevState.On);
                act.Location = new Point(right - act.Width, (h - act.Height) / 2);
                row.Controls.Add(act);
                right = act.Left - D(10);
            }

            Label name = Ui.Text(v.Name, Fonts.Strong(14.5f * sc), p.Text, p.Surface);
            name.AutoEllipsis = true;
            name.AutoSize = false;
            int tx = g.Right + D(14);
            name.Size = new Size(Math.Max(D(40), right - tx), name.PreferredHeight);
            Label detail = Ui.Text(DetailText(v), Fonts.Body(13f * sc), v.Error != null && v.State == DevState.Off ? p.Danger : p.Muted, p.Surface);
            detail.AutoEllipsis = true;
            detail.AutoSize = false;
            detail.Size = new Size(Math.Max(D(40), right - tx), detail.PreferredHeight);
            bool bar = job != null && !failed;
            int block = name.Height + D(2) + detail.Height + (bar ? D(8) : 0);
            name.Location = new Point(tx, (h - block) / 2);
            detail.Location = new Point(tx, name.Bottom + D(2));
            row.Controls.Add(name);
            row.Controls.Add(detail);
            new ToolTip().SetToolTip(detail, v.Error);
            rowDetails[v.Id] = detail;
            if (!bar) return;
            jobBar = new ProgressLine(sc, Math.Max(D(40), right - tx));
            jobBar.Location = new Point(tx, detail.Bottom + D(4));
            jobBar.Value = job.Progress;
            row.Controls.Add(jobBar);
        }

        private string DetailText(VirtualPhone v)
        {
            SetupJob job = v.Pending ? app.Job : null;
            if (job != null) return job.Phase == JobPhase.Download ? job.Detail : job.Title;
            if (v.InUse) return v.Detail() + ", " + L.T("stateInUse");
            if (v.External) return v.Detail();
            string st = v.State == DevState.On ? L.T("stateOn") : v.State == DevState.Starting ? L.T("stateStarting") : v.State == DevState.Stopping ? L.T("stateStopping") : L.T("stateOff");
            if (v.State == DevState.Off && v.Error != null) return v.Error;
            if (v.State == DevState.Off && !app.Dm.Checked) st = L.T("stateChecking");
            return v.Detail() + ", " + st;
        }

        private ContextMenuStrip NewMenu()
        {
            ContextMenuStrip m = new ContextMenuStrip();
            m.ShowImageMargin = false;
            m.Renderer = new MenuRenderer();
            m.BackColor = Theme.P.Surface;
            m.Font = Fonts.Body(14f * sc);
            m.Padding = new Padding(2, 4, 2, 4);
            m.Closed += delegate { BeginInvoke((Action)delegate { m.Dispose(); }); };
            return m;
        }

        private void ShowRowMenu(VirtualPhone v, Control anchor)
        {
            ContextMenuStrip m = NewMenu();
            ToolStripMenuItem change = new ToolStripMenuItem(L.T("editPhone"), null, delegate { editing = v; SelectTab(PageCreate); });
            change.Enabled = v.State == DevState.Off;
            m.Items.Add(change);
            m.Items.Add(new ToolStripMenuItem(L.T("openFolder"), null, delegate
            {
                try { using (Process.Start("explorer.exe", "\"" + Path.Combine(Sdk.AvdHome, v.Avd + ".avd") + "\"")) { } } catch { }
            }));
            ToolStripMenuItem del = new ToolStripMenuItem(L.T("delete"), null, delegate
            {
                if (Dialogs.Confirm(this, L.T("deleteTitle"), L.F("confirmDelete", v.Name), L.T("delete"), true)) app.Dm.Delete(v);
            });
            del.Enabled = v.State == DevState.Off;
            m.Items.Add(del);
            m.Show(anchor, new Point(anchor.Width - m.PreferredSize.Width, anchor.Height));
        }

        private void BuildCreate()
        {
            Palette p = Theme.P;
            bool edit = editing != null;
            int pad = D(24), cw = content.Width - 2 * pad, row = D(62);
            Label title = Ui.Text(L.T(edit ? "editTitle" : "createTitle"), Fonts.Head(19f * sc), p.Text, p.Bg);
            title.Location = new Point(pad + D(2), pad - D(4));
            content.Controls.Add(title);
            bool license = !edit && !Sdk.LicenseAccepted;
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, title.Bottom + D(14), cw, edit ? row * 2 : row * 4 + D(74) + (license ? D(74) : 0));
            int y = 0, n = 1;
            foreach (VirtualPhone v in app.Dm.Snapshot()) if (v.Name.StartsWith("Twinphone")) n++;
            createName = new TextField(sc, edit ? editing.Name : n == 1 ? "Twinphone" : "Twinphone " + n, D(220));
            AddRow(card, y, row, L.T("name"), null, createName);
            y += row; card.Dividers.Add(y);
            createAccept = null;
            if (!edit)
            {
                string[] versions = new string[Sdk.Apis.Length];
                for (int i = 0; i < versions.Length; i++) versions[i] = Sdk.AndroidName(Sdk.Apis[i]);
                createVersion = new Segmented(sc, versions, 0);
                AddRow(card, y, row, L.T("version"), null, createVersion);
                y += row; card.Dividers.Add(y);
                createPlay = new Toggle(sc, true);
                AddRow(card, y, D(74), L.T("withPlay"), L.T("withPlayHint"), createPlay);
                y += D(74); card.Dividers.Add(y);
            }
            int power = 1;
            if (edit) power = editing.RamMb <= 2048 ? 0 : editing.RamMb <= 3072 ? 1 : 2;
            createPower = new Segmented(sc, new[] { L.T("light"), L.T("balanced"), L.T("strong") }, power);
            AddRow(card, y, row, L.T("power"), null, createPower);
            y += row;
            if (!edit)
            {
                card.Dividers.Add(y);
                string[] names = new string[StorageSizes.Length];
                for (int i = 0; i < names.Length; i++) names[i] = StorageSizes[i] + "\u00A0" + L.T("gb");
                createStorage = new Segmented(sc, names, 1);
                AddRow(card, y, row, L.T("storage"), null, createStorage);
                y += row;
            }
            if (license)
            {
                card.Dividers.Add(y);
                createAccept = new Toggle(sc, false);
                createAccept.Changed += delegate { UpdateCreate(); };
                PillButton read = new PillButton(sc, L.T("readLicense"), false, null, 34);
                read.Click += delegate { ShowLicense(read); };
                AddRow(card, y, D(74), L.T("accept"), L.T("acceptHint"), createAccept);
                read.Location = new Point(createAccept.Left - D(12) - read.Width, y + (D(74) - read.Height) / 2);
                card.Controls.Add(read);
                foreach (Control c in card.Controls) if (c is Label && c.Top >= y) c.MaximumSize = new Size(read.Left - D(32), 0);
            }
            content.Controls.Add(card);

            createButton = new PillButton(sc, L.T(edit ? "save" : "create"), true, delegate { if (edit) SaveEdit(); else DoCreate(); });
            createButton.Location = new Point(pad + cw - createButton.Width, card.Bottom + D(18));
            PillButton cancel = new PillButton(sc, L.T("cancel"), false, delegate { GoHome(); });
            cancel.Location = new Point(createButton.Left - D(10) - cancel.Width, createButton.Top);
            content.Controls.Add(createButton);
            content.Controls.Add(cancel);
            createHint = Ui.Text("", Fonts.Body(13f * sc), p.Muted, p.Bg);
            createHint.MaximumSize = new Size(cancel.Left - pad - D(16), 0);
            createHint.Location = new Point(pad + D(2), createButton.Top + D(10));
            content.Controls.Add(createHint);
            createName.Changed += delegate { UpdateCreate(); };
            if (!edit)
            {
                createVersion.Changed += delegate { UpdateCreate(); };
                createPlay.Changed += delegate { UpdateCreate(); };
            }
            UpdateCreate();
        }

        private void ShowLicense(PillButton from)
        {
            from.Enabled = false;
            app.LoadLicense(delegate(string text)
            {
                if (IsDisposed) return;
                if (!from.IsDisposed) from.Enabled = true;
                if (text == null) { Dialogs.Info(this, L.T("licenseTitle"), L.T("errNetwork")); return; }
                using (TextDialog d = new TextDialog(L.T("licenseTitle"), L.T("licenseHint"), text, 340, null, null)) d.ShowDialog(this);
            });
        }

        private void UpdateCreate()
        {
            if (createHint == null) return;
            bool ok = createName.Value.Trim().Length > 0;
            string hint = "";
            bool bad = false;
            if (editing == null)
            {
                int api = Sdk.Apis[createVersion.SelectedIndex];
                bool play = createPlay.Checked;
                List<string> missing = Sdk.Missing(api, play);
                if (createAccept != null && !createAccept.Checked && missing.Count > 0) ok = false;
                if (app.Job != null) ok = false;
                if (missing.Count == 0) hint = L.T("noDownload");
                else
                {
                    string key = string.Join("|", missing.ToArray());
                    long size;
                    if (Program.Demo) sizes[key] = 2390000000;
                    if (!sizes.TryGetValue(key, out size))
                    {
                        hint = L.T("sizeChecking");
                        sizes[key] = -1;
                        app.LoadSize(api, play, delegate(long v)
                        {
                            if (v > 0) sizes[key] = v; else sizes.Remove(key);
                            if (IsDisposed || createHint == null) return;
                            if (v > 0) UpdateCreate(); else SetCreateHint(L.T("sizeUnknown"), false);
                        });
                    }
                    else if (size < 0) hint = L.T("sizeChecking");
                    else
                    {
                        long need = Sdk.SpaceNeeded(size), free = Program.Demo ? long.MaxValue : Sdk.FreeSpace();
                        bad = free < need;
                        if (bad) ok = false;
                        hint = bad ? L.F("errSpace", Format.Size(need), Format.Size(free)) : L.F("download", Format.Size(size), Format.Size(need));
                    }
                }
            }
            SetCreateHint(hint, bad);
            createButton.Enabled = ok;
            createButton.Invalidate();
        }

        private void SetCreateHint(string text, bool bad)
        {
            createHint.Text = text;
            createHint.ForeColor = bad ? Theme.P.Danger : Theme.P.Muted;
            createHint.Top = createButton.Top + (createButton.Height - createHint.PreferredHeight) / 2;
        }

        private void DoCreate()
        {
            string name = createName.Value.Trim();
            if (name.Length == 0 || app.Job != null) return;
            int pi = createPower.SelectedIndex;
            SetupJob job = new SetupJob();
            job.Name = name;
            job.Api = Sdk.Apis[createVersion.SelectedIndex];
            job.PlayStore = createPlay.Checked;
            job.RamMb = Ram[pi];
            job.Cores = CoresFor(pi);
            job.StorageGb = StorageSizes[createStorage.SelectedIndex];
            app.CreatePhone(job);
            SelectTab(0);
        }

        private void SaveEdit()
        {
            VirtualPhone v = editing;
            string name = createName.Value.Trim();
            if (name.Length == 0) return;
            try
            {
                if (v.State == DevState.Off) DeviceManager.Change(v, name, Ram[createPower.SelectedIndex], CoresFor(createPower.SelectedIndex));
            }
            catch (Exception ex)
            {
                Log.Error("Change phone: " + ex);
                Dialogs.Info(this, L.T("editTitle"), L.T("errOther"));
                return;
            }
            System.Threading.ThreadPool.QueueUserWorkItem(delegate { app.Dm.Refresh(); });
            GoHome();
        }

        private void BuildPhoneApp()
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad;
            Label title = Ui.Text(L.T("phoneTitle"), Fonts.Head(21f * sc), p.Text, p.Bg);
            title.Location = new Point(pad + D(2), D(20));
            content.Controls.Add(title);
            Label sub = Ui.Text(L.T("phoneHint"), Fonts.Body(14f * sc), p.Muted, p.Bg);
            sub.MaximumSize = new Size(cw, 0);
            sub.Location = new Point(pad + D(3), title.Top + title.PreferredHeight + D(4));
            content.Controls.Add(sub);

            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, sub.Top + sub.PreferredHeight + D(18), cw, D(300));
            QrBox qr = new QrBox(sc, Program.PhonePage, 236);
            qr.Location = new Point(D(24), (card.Height - qr.Height) / 2);
            card.Controls.Add(qr);
            int x = qr.Right + D(24), y = D(36), width = card.Width - x - D(20);
            string[] steps = { "phone1", "phone2", "phone3" };
            for (int i = 0; i < steps.Length; i++)
            {
                StepDot dot = new StepDot(sc, i + 1, false, true);
                dot.Location = new Point(x, y + i * D(80));
                card.Controls.Add(dot);
                Label t = Ui.Text(L.T(steps[i]), Fonts.Body(14f * sc), p.Text, p.Surface);
                t.MaximumSize = new Size(width - dot.Width - D(14), 0);
                t.Location = new Point(dot.Right + D(14), dot.Top + Math.Max(0, (dot.Height - t.PreferredHeight) / 2));
                card.Controls.Add(t);
            }
            content.Controls.Add(card);

            PillButton done = new PillButton(sc, L.T("done"), true, delegate { GoHome(); });
            done.Location = new Point(pad + cw - done.Width, card.Bottom + D(18));
            content.Controls.Add(done);
            PillButton open = new PillButton(sc, L.T("openPage"), false, delegate { Program.OpenPath(Program.PhonePage); });
            open.Location = new Point(pad, done.Top);
            content.Controls.Add(open);
            PillButton copy = null;
            copy = new PillButton(sc, L.T("copyLink"), false, delegate
            {
                try { Clipboard.SetText(Program.PhonePage); copy.Say(L.T("copied")); } catch (Exception ex) { Log.Warn("Clipboard: " + ex.Message); }
            });
            copy.Location = new Point(open.Right + D(10), done.Top);
            content.Controls.Add(copy);
        }

        private void BuildSettings()
        {
            int pad = D(24);
            Segmented tabs = new Segmented(sc, new[] { L.T("setGeneral"), L.T("setPhones"), L.T("setConnection") }, group);
            tabs.Location = new Point(pad, D(20));
            tabs.Changed += delegate { group = tabs.SelectedIndex; Rebuild(); };
            content.Controls.Add(tabs);
            int top = tabs.Bottom + D(16);
            if (group == 1) BuildPhoneSettings(top);
            else if (group == 2) BuildConnectionSettings(top);
            else BuildGeneralSettings(top);
        }

        private Card SettingsCard(int top, int rows, int row)
        {
            Card card = new Card(sc);
            card.Bounds = new Rectangle(D(24), top, content.Width - D(48), rows * row);
            for (int i = 1; i < rows; i++) card.Dividers.Add(row * i);
            content.Controls.Add(card);
            return card;
        }

        private void FlagRow(Card card, int index, int row, string key, bool value, string hint)
        {
            Toggle t = new Toggle(sc, value);
            t.Changed += delegate { app.SetFlag(key, t.Checked); };
            AddRow(card, row * index, row, L.T(key), hint, t);
        }

        private void BuildGeneralSettings(int top)
        {
            int row = D(70);
            Card card = SettingsCard(top, 5, row);
            Segmented lang = new Segmented(sc, new[] { "English", "Français" }, app.Cfg.Language == "fr" ? 1 : 0);
            lang.Changed += delegate { string v = lang.SelectedIndex == 1 ? "fr" : "en"; BeginInvoke((Action)delegate { app.SetLanguage(v); }); };
            AddRow(card, 0, row, L.T("language"), null, lang);
            string[] modes = { "light", "system", "dark" };
            Segmented theme = new Segmented(sc, new[] { L.T("themeLight"), L.T("themeSystem"), L.T("themeDark") }, Array.IndexOf(modes, app.Cfg.Theme));
            theme.Changed += delegate { string v = modes[theme.SelectedIndex]; BeginInvoke((Action)delegate { app.SetTheme(v); }); };
            AddRow(card, row, row, L.T("theme"), null, theme);
            Toggle startup = new Toggle(sc, app.Cfg.StartWithWindows);
            startup.Changed += delegate { app.SetStartup(startup.Checked); };
            AddRow(card, row * 2, row, L.T("startup"), null, startup);
            AddRow(card, row * 3, row, L.T("logs"), L.T("logsHint"), new PillButton(sc, L.T("open"), false, delegate { OpenLogs(); }, 34));
            if (Program.Packaged || DevTools.StoreLook)
            {
                Toggle desk = new Toggle(sc, Install.StoreShortcut);
                desk.Changed += delegate { Install.SetStoreShortcut(desk.Checked); };
                AddRow(card, row * 4, row, L.T("wDesktop"), null, desk);
            }
            else if (Install.IsInstalledCopy)
                AddRow(card, row * 4, row, L.T("uninstallTitle"), L.T("uninstallHint"), new PillButton(sc, L.T("uninstall"), false, delegate { Uninstall(); }, 34));
            else
                AddRow(card, row * 4, row, L.T("installTitle"), L.T("installHint"), new PillButton(sc, L.T("install"), false, delegate { if (app.Job == null && app.StorageProgress < 0) InstallNow(); }, 34));
        }

        private void BuildPhoneSettings(int top)
        {
            int row = D(70);
            Card card = SettingsCard(top, 6, row);
            FlagRow(card, 0, row, "startLast", app.Cfg.StartLast, null);
            FlagRow(card, 1, row, "stopOnQuit", app.Cfg.StopOnQuit, null);
            FlagRow(card, 2, row, "showWindow", app.Cfg.ShowWindow, L.T("nextStart"));
            FlagRow(card, 3, row, "findOthers", app.Cfg.FindOthers, L.T("findOthersHint"));
            Segmented gfx = new Segmented(sc, new[] { L.T("gfxCard"), L.T("gfxCpu") }, app.Cfg.SoftwareGraphics ? 1 : 0);
            gfx.Changed += delegate { app.SetFlag("softwareGraphics", gfx.SelectedIndex == 1); };
            AddRow(card, row * 4, row, L.T("graphics"), L.T("nextStart"), gfx);
            PillButton change = new PillButton(sc, L.T("change"), false, delegate { ChangeStorage(); }, 34);
            change.Enabled = app.Job == null && app.StorageProgress < 0;
            AddRow(card, row * 5, row, L.T("storageFolder"), " ", change);
            storageHint = (Label)card.Controls[card.Controls.Count - 1];
            storageHint.MaximumSize = Size.Empty;
            storageHint.AutoSize = false;
            storageHint.AutoEllipsis = true;
            storageHint.Size = new Size(change.Left - D(36), storageHint.PreferredHeight);
            storageHint.Text = Program.Demo ? @"D:\Twinphone" : Sdk.Home;
        }

        private void ChangeStorage()
        {
            string target;
            using (FolderBrowserDialog d = new FolderBrowserDialog())
            {
                d.Description = L.T("pickStorage");
                if (d.ShowDialog(this) != DialogResult.OK) return;
                target = Path.GetFileName(d.SelectedPath).Equals("Twinphone", StringComparison.OrdinalIgnoreCase) ? d.SelectedPath : Path.Combine(d.SelectedPath, "Twinphone");
            }
            if (string.Equals(Path.GetFullPath(target).TrimEnd('\\'), Path.GetFullPath(Sdk.Home).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) return;
            string problem = app.StorageError(target);
            if (problem != null) { Dialogs.Info(this, L.T("storageFolder"), problem); return; }
            if (!Dialogs.Confirm(this, L.T("storageFolder"), L.F(Program.Packaged ? "storageAskStore" : "storageAsk", target), L.T("move"), false)) return;
            app.MoveStorage(target, delegate(string error)
            {
                if (IsDisposed) return;
                Rebuild();
                if (error != null) Dialogs.Info(this, L.T("storageFolder"), error);
            });
        }

        private void BuildConnectionSettings(int top)
        {
            int row = D(78);
            Card card = SettingsCard(top, 4, row);
            Pane box = new Pane();
            box.BackColor = Theme.P.Surface;
            TextField port = new TextField(sc, app.Cfg.Port.ToString(), D(92));
            port.DigitsOnly(5);
            Action apply = delegate
            {
                int v;
                int.TryParse(port.Value, out v);
                string error = app.SetPort(v);
                if (error != null) Dialogs.Info(this, L.T("port"), error); else Rebuild();
            };
            PillButton save = new PillButton(sc, L.T("apply"), false, delegate { apply(); });
            save.Enabled = false;
            port.Changed += delegate { save.Enabled = port.Value != app.Cfg.Port.ToString(); save.Invalidate(); };
            port.OnEnter(apply);
            save.Location = new Point(port.Width + D(8), 0);
            box.Size = new Size(save.Right, D(40));
            box.Controls.Add(port);
            box.Controls.Add(save);
            AddRow(card, 0, row, L.T("port"), L.T("portHint"), box);
            FlagRow(card, 1, row, "allowPairing", app.Cfg.AllowPairing, L.T("allowPairingHint"));
            List<PairedPhone> phones = Phones.All();
            PillButton manage = null;
            manage = new PillButton(sc, L.T("manage"), false, delegate { ShowPaired(manage); }, 34);
            manage.Enabled = phones.Count > 0;
            AddRow(card, row * 2, row, L.T("paired"), phones.Count == 0 ? L.T("pairedNone") : L.F(phones.Count == 1 ? "pairedOne" : "pairedMany", phones.Count), manage);
            bool store = Program.Packaged || DevTools.StoreLook;
            PillButton fw = store ? new PillButton(sc, L.T("help"), false, delegate { ShowFirewallHelp(); }, 34)
                : new PillButton(sc, app.FirewallReady ? L.T("firewallOk") : L.T("allow"), !app.FirewallReady, delegate { app.AllowFirewall(); }, 34);
            fw.Enabled = store || !app.FirewallReady;
            AddRow(card, row * 3, row, L.T("firewallTitle"), L.T(store ? "firewallStore" : "firewallHint"), fw);
        }

        private void ShowFirewallHelp()
        {
            using (TextDialog d = FirewallHelp(app.Cfg.Port)) d.ShowDialog(this);
        }

        public static TextDialog FirewallHelp(int port)
        {
            string command = Firewall.Command(port);
            return new TextDialog(L.T("firewallTitle"), L.T("firewallSteps"), command, 190, L.T("copyCommand"), delegate
            {
                try { Clipboard.SetText(command); } catch (Exception ex) { Log.Warn("Clipboard: " + ex.Message); }
            });
        }

        private void ShowPaired(Control anchor)
        {
            ContextMenuStrip m = NewMenu();
            List<PairedPhone> phones = Phones.All();
            phones.Sort(delegate(PairedPhone a, PairedPhone b) { return b.LastSeen.CompareTo(a.LastSeen); });
            foreach (PairedPhone x in phones.GetRange(0, Math.Min(8, phones.Count)))
            {
                string id = x.Id;
                m.Items.Add(new ToolStripMenuItem(L.F("forgetOne", x.Name.Replace("&", "&&")), null, delegate { Phones.Forget(id); Rebuild(); }));
            }
            m.Items.Add(new ToolStripSeparator());
            m.Items.Add(new ToolStripMenuItem(L.T("forgetAll"), null, delegate
            {
                if (!Dialogs.Confirm(this, L.T("paired"), L.T("forgetAsk"), L.T("forgetAll"), true)) return;
                Phones.Forget(null);
                Rebuild();
            }));
            m.Show(anchor, new Point(anchor.Width - m.PreferredSize.Width, anchor.Height));
        }

        private void BuildAbout()
        {
            Palette p = Theme.P;
            int width = content.Width;
            ImageBox icon = new ImageBox(sc, Icons.App(D(88), Mark.Ready));
            icon.Location = new Point((width - icon.Width) / 2, D(64));
            content.Controls.Add(icon);
            Label name = Ui.Centered("Twinphone", Fonts.Head(24f * sc), p.Text, p.Bg, width, icon.Bottom + D(14));
            content.Controls.Add(name);
            Label version = Ui.Centered(L.F("versionLabel", Program.Version), Fonts.Body(13.5f * sc), p.Muted, p.Bg, width, name.Bottom + D(2));
            content.Controls.Add(version);
            int inner = width - D(120);
            Label about = Ui.Centered(L.T("about"), Fonts.Body(15f * sc), p.Text, p.Bg, inner, version.Bottom + D(18));
            about.Left = (width - inner) / 2;
            content.Controls.Add(about);
            NovaLink nova = new NovaLink(sc, "NovaFox", L.T("novaSub"));
            nova.Location = new Point((width - nova.Width) / 2, about.Bottom + D(30));
            content.Controls.Add(nova);
            Label legal = Ui.Centered(L.T("legal"), Fonts.Body(12f * sc), p.Muted, p.Bg, inner, 0);
            legal.Location = new Point((width - inner) / 2, content.Height - D(24) - legal.Height);
            content.Controls.Add(legal);
        }

        private static void OpenLogs()
        {
            try
            {
                Directory.CreateDirectory(Program.LogsDir);
                using (Process.Start("explorer.exe", "\"" + Program.LogsDir + "\"")) { }
            }
            catch (Exception ex) { Log.Error("Could not open logs folder: " + ex.Message); }
        }
    }
}
