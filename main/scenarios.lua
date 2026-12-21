-- Fictional planning assumptions. These are not measured event frequencies.
local S={}
S.frequencies={
  {label="FIXED ONLY",chance=0},
  {label="OCCASIONAL",chance=0.25},
  {label="SOME CHANGE",chance=0.50},
  {label="FREQUENT",chance=0.75},
}
S.events={
  {id="shift",title="Shift runs late",min=2,max=5,risk="shift",description="A work shift takes longer than planned, including the trip home."},
  {id="deadline",title="Deadline pileup",min=2,max=6,risk="deadline",description="An assignment needs another focused block before it is due."},
  {id="travel",title="Travel disruption",min=1,max=3,description="A delayed trip takes time you expected to use elsewhere."},
  {id="errand",title="Unexpected errand",min=2,max=4,description="A necessary personal errand uses part of a flexible evening."},
  {id="team",title="Group task follow-up",min=1,max=4,description="A shared task needs one extra planning or revision session."},
}
return S
